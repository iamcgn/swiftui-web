#!/usr/bin/env python3
"""An API surface as a set of keys, from a folder of symbol graphs (`*.symbols.json`).

A key is a symbol's path components joined by dots: `View.navigationTitle(_:)`,
`Button.init(_:action:)`, `ScrollViewReader`. Overloads that differ only in their types share
a key, so the diff counts names and argument labels, not every generic variant. The module a
symbol is declared in is kept but not part of the key: Apple splits SwiftUI across SwiftUI and
SwiftUICore, and SwiftUIWeb across SwiftUIWebCore, SwiftUIWebUIKit and the framework modules.

  surface.py apple <dir> -o apple.json   # one subfolder per Apple module (apple-symbols.sh)
  surface.py ours <dir> -o ours.json     # the graphs a SwiftUIWeb build emitted

Left out: underscored names, symbols synthesized from protocol extensions (`::SYNTHESIZED::`,
the same member repeated on every conforming type), and symbols unavailable or obsoleted on
iOS. Deprecated symbols are kept and marked.

Added on our side: the members the compiler writes for a conformance and that a symbol graph
of source code leaves out, while Apple's graphs (from module interfaces) list them. A type that
conforms to Equatable or Hashable has `==` (and `hash(into:)`, `hashValue`), Encodable and
Decodable `encode(to:)` and `init(from:)`, RawRepresentable `rawValue`, `init(rawValue:)` and
`RawValue`, CaseIterable `allCases` and `AllCases`; and a type with a `body` or
`makeBody(configuration:)` has its inferred `Body`, one with `makeIterator()` or
`makeAsyncIterator()` its `Iterator` or `AsyncIterator`, when the type conforms to a protocol
that declares that associated type (View, a style protocol, Sequence, AsyncSequence).
And a nested typealias that names one of our types reaches that type's members, as it does
in Swift: `Font.TextStyle.body` where `Font.TextStyle` is `FontTextStyle`.
"""
import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from sweep import OURS  # noqa: E402

IOS_DOMAINS = {"iOS", "iPadOS", "*"}
# The modules an app sees through SwiftUIWeb on wasm; a build's graphs also hold its packages'
# (swift-syntax, JavaScriptKit), which are not API an app reaches for. The set is SwiftUIWeb's own
# modules below plus every module an app can import (sweep.OURS), so the shadows count too:
# `LocalAuthentication`, `os` and `OSLog`, `UniformTypeIdentifiers` and the rest read 0% or less
# than they have when only this list was read.
OUR_MODULES = OURS | {
    "SwiftUI", "SwiftUIWebCore", "SwiftUIWebUIKit", "SwiftUIWebCanvas", "Charts", "MapKit", "CoreLocation",
    "AVFoundation", "AVFAudio", "AVKit", "Speech", "SwiftData", "UserNotifications", "UserNotificationsHost", "WebKit", "UIKit", "UIKitWebCore",
    "WebFoundation", "SwiftFoundation", "WebFoundationFormats", "WebDecimalFormats", "WebCombine", "WebGraphics", "Foundation", "Combine", "Security", "SafariServices",
    "CoreData", "WebCoreData", "CryptoKit", "CoreHaptics", "CoreImage", "WebCoreImage", "WidgetKit", "StoreKit", "AppIntents", "Photos", "PhotosUI", "AuthenticationServices", "CoreMotion", "ActivityKit", "BackgroundTasks", "TipKit", "Symbols", "Translation", "_Translation_SwiftUI", "CloudKit", "JavaScriptCore",
}
SKIP_KINDS = {"swift.deinit"}
# The members the compiler writes for a conformance, by the protocol's identifier.
DERIVED = {
    "s:SQ": ["==(_:_:)"],                                          # Equatable
    "s:SH": ["==(_:_:)", "hash(into:)", "hashValue"],              # Hashable
    "s:SE": ["encode(to:)"],                                       # Encodable
    "s:Se": ["init(from:)"],                                       # Decodable
    "s:SY": ["rawValue", "init(rawValue:)", "RawValue"],           # RawRepresentable
    "s:s12CaseIterableP": ["allCases", "AllCases"],                # CaseIterable
}
DERIVED_BY_NAME = {"Swift.Equatable": "s:SQ", "Swift.Hashable": "s:SH", "Swift.Encodable": "s:SE",
                   "Swift.Decodable": "s:Se", "Swift.RawRepresentable": "s:SY", "Swift.CaseIterable": "s:s12CaseIterableP"}
# Associated types inferred from a member: the member's key ending, then the type's name.
INFERRED = {"body": "Body", "makeBody(configuration:)": "Body", "makeIterator()": "Iterator",
            "makeAsyncIterator()": "AsyncIterator"}


def symbols(path: Path):
    data = json.loads(path.read_text())
    module = data.get("module", {}).get("name", path.name.split(".")[0].split("@")[0])
    for s in data.get("symbols", []):
        yield module, s


def entry(s, apple, hidden=False):
    """A symbol's key and facts, or None when it is left out. `hidden` reads a symbol under an
    underscored top-level type (`_SwiftUIFontAttribute.name`), which a public alias can name."""
    pid = s.get("identifier", {}).get("precise", "")
    if "::SYNTHESIZED::" in pid:
        return None
    pc = s.get("pathComponents") or []
    if not pc or any(c.startswith("_") for c in pc[1:]) or pc[0].startswith("_") != hidden:
        return None
    kind = s.get("kind", {}).get("identifier", "")
    if kind in SKIP_KINDS:
        return None
    if s.get("accessLevel") not in (None, "public", "open"):
        return None
    deprecated = False
    for a in s.get("availability") or []:
        if a.get("domain") not in IOS_DOMAINS:
            continue
        if a.get("isUnconditionallyUnavailable") or "obsoleted" in a:
            return None
        if a.get("isUnconditionallyDeprecated") or "deprecated" in a:
            deprecated = True
    if apple:
        # A symbol whose availability names other platforms but not iOS is not on iOS.
        domains = {a.get("domain") for a in s.get("availability") or [] if "introduced" in a}
        if domains and not domains & {"iOS", "iPadOS", "*"}:
            return None
    return ".".join(pc), {"kind": kind.replace("swift.", ""), "deprecated": deprecated}


def relationships(path: Path):
    return json.loads(path.read_text()).get("relationships", [])


# The protocols outside SwiftUIWeb's graphs that declare an inferred associated type, by
# identifier and by the name a graph falls back to.
# (The standard library's collection protocols refine Sequence there, outside our graphs.)
INFERRED_BY = {
    "Iterator": {"s:ST", "Swift.Sequence", "s:Sl", "Swift.Collection", "s:SK", "Swift.BidirectionalCollection",
                 "s:Sk", "Swift.RandomAccessCollection", "s:SM", "Swift.MutableCollection",
                 "s:Sm", "Swift.RangeReplaceableCollection"},
    "AsyncIterator": {"s:Sci", "_Concurrency.AsyncSequence"},
}


def add_derived(bucket, paths, rels):
    """Our side's compiler-written conformance members and inferred associated types (above). An
    associated type is inferred only for a type that conforms, directly or through a protocol that
    refines one, to a protocol that declares it: `Example.body` alone makes no `Example.Body`."""
    extended = {r["source"]: r["target"] for r in rels if r.get("kind") == "extensionTo"}
    conforms = {}
    for r in rels:
        if r.get("kind") != "conformsTo":
            continue
        source = extended.get(r.get("source"), r.get("source"))
        conforms.setdefault(source, set()).update(x for x in (r.get("target"), r.get("targetFallback")) if x)
        protocol = r.get("target", "")
        protocol = protocol if protocol in DERIVED else DERIVED_BY_NAME.get(r.get("targetFallback", ""), protocol)
        if protocol not in DERIVED or source not in paths:
            continue
        key, module = paths[source]
        for member in DERIVED[protocol]:
            bucket.setdefault(f"{key}.{member}", {"kind": "derived", "deprecated": False, "module": module})
    # A protocol's refinements: a type conforming to `P: View` conforms to View too.
    refines = {}
    for r in rels:
        if r.get("kind") in ("inheritsFrom", "conformsTo"):
            refines.setdefault(r.get("source"), set()).update(x for x in (r.get("target"), r.get("targetFallback")) if x)

    def all_protocols(ids):
        seen, pending = set(), list(ids)
        while pending:
            p = pending.pop()
            if p not in seen:
                seen.add(p)
                pending.extend(refines.get(p, ()))
        return seen

    # The protocols in our graphs that declare each inferred associated type (`View.Body`).
    declares = {name: set(ids) for name, ids in INFERRED_BY.items()}
    for pid, (key, _) in paths.items():
        for name in set(INFERRED.values()):
            if bucket.get(f"{key}.{name}", {}).get("kind") == "associatedtype":
                declares.setdefault(name, set()).add(pid)
    by_key = {key: pid for pid, (key, _) in paths.items()}
    for key, info in list(bucket.items()):
        parent, _, last = key.rpartition(".")
        if not parent or last not in INFERRED:
            continue
        name = INFERRED[last]
        if all_protocols(conforms.get(by_key.get(parent), ())) & declares.get(name, set()):
            bucket.setdefault(f"{parent}.{name}", {"kind": "derived", "deprecated": False, "module": info["module"]})


def alias_target(s):
    """The identifier of the type a typealias names, when it names one type and nothing more
    (`typealias TextStyle = FontTextStyle`); None for a generic or composed alias."""
    if s.get("kind", {}).get("identifier") != "swift.typealias":
        return None
    frags = s.get("declarationFragments") or []
    for i, f in enumerate(frags):
        if f.get("kind") == "text" and "=" in f.get("spelling", ""):
            rest = [g for g in frags[i + 1:] if not (g.get("kind") == "text" and not g.get("spelling", "").strip())]
            if len(rest) == 1 and rest[0].get("kind") == "typeIdentifier":
                return rest[0].get("preciseIdentifier")
            return None
    return None


def add_aliased(bucket, paths, aliases, hidden):
    """A nested typealias reaches the members of the type it names (`Font.TextStyle.body` is
    `FontTextStyle.body`), while a symbol graph lists them only under the type. The type may be
    an underscored one whose members are read into `hidden` only for this. Repeats so an alias of
    a type that itself holds aliases reaches theirs too."""
    for _ in range(4):
        added = False
        for alias, target in aliases.items():
            if alias not in paths or target not in paths:
                continue
            alias_key, target_key = paths[alias][0], paths[target][0]
            if alias_key == target_key or alias_key.startswith("_"):
                continue
            prefix = target_key + "."
            for key, info in list(bucket.items()) + list(hidden.items()):
                if key.startswith(prefix):
                    new = alias_key + key[len(target_key):]
                    if new not in bucket:
                        bucket[new] = dict(info)
                        added = True
        if not added:
            break


def collect(folder: Path, apple: bool, group_by_folder: bool):
    out = {}
    paths, rels, aliases = {}, [], {}
    hidden, hidden_paths = {}, {}
    for f in sorted(folder.rglob("*.symbols.json")):
        group = f.parent.name if group_by_folder else None
        for module, s in symbols(f):
            if not apple and module not in OUR_MODULES:
                continue
            e = entry(s, apple)
            if not e:
                h = None if apple else entry(s, apple, hidden=True)
                if h:
                    pid = s.get("identifier", {}).get("precise", "")
                    hidden_paths[pid] = (h[0], module)
                    h[1]["module"] = module
                    hidden.setdefault(h[0], h[1])
                continue
            key, info = e
            info["module"] = group or module
            pid = s.get("identifier", {}).get("precise", "")
            paths[pid] = (key, info["module"])
            target = None if apple else alias_target(s)
            if target:
                aliases[pid] = target
            bucket = out.setdefault(info["module"] if apple else "all", {})
            prev = bucket.get(key)
            # An overload that is not deprecated keeps the key current.
            if prev is None or (prev["deprecated"] and not info["deprecated"]):
                bucket[key] = info
        if not apple:
            rels.extend(relationships(f))
    if not apple and "all" in out:
        add_derived(out["all"], paths, rels)
        add_derived(hidden, hidden_paths, rels)
        add_aliased(out["all"], {**hidden_paths, **paths}, aliases, hidden)
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("side", choices=["apple", "ours"])
    ap.add_argument("folder")
    ap.add_argument("-o", "--out", required=True)
    args = ap.parse_args()
    folder = Path(args.folder)
    data = collect(folder, args.side == "apple", group_by_folder=args.side == "apple")
    meta = {}
    if (folder / "sdk-version").exists():
        meta["sdk"] = (folder / "sdk-version").read_text().strip()
    Path(args.out).write_text(json.dumps({"meta": meta, "modules": data}))
    for m, keys in sorted(data.items()):
        print(f"{m}: {len(keys)} keys ({sum(1 for v in keys.values() if v['deprecated'])} deprecated)")


if __name__ == "__main__":
    main()
