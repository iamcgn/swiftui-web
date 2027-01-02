"""The Swift files of an Xcode project's iOS app target, read from its `project.pbxproj`.

A repository often holds several apps and extensions side by side (a macOS app, an iOS app, a
share extension, widgets, a watch app) that share some folders and each declare their own copy of
other types. Building every Swift file outside the packages as one module redeclares those types,
so the sweep takes the iOS app's own files when the project says which they are: the files of its
Sources build phase, the files of the folders it synchronises (Xcode 16's folder references, less
their membership exceptions, plus files other targets' folders lend it), and the same for the
frameworks and static libraries it depends on. Extensions it embeds are left out, and so are files
in the project's folder that no target compiles (Xcode does not build them either), and files the
project builds only for other platforms (a platform filter of macOS alone). Files outside the
project's folder (another project's app, in a repository of several) are the sweep's to keep. The
target's active compilation conditions (`TARGET_APP`) are read too, for the app module's defines.

The format is an old-style (OpenStep) property list; `parse` reads it into dictionaries, lists
and strings.
"""
import os
import re
from pathlib import Path

_TOKEN = re.compile(r'\s+|//[^\n]*|/\*.*?\*/|"((?:[^"\\]|\\.)*)"|([^\s{}()=;,"]+)|([{}()=;,])', re.S)
_ESCAPES = {"n": "\n", "t": "\t", '"': '"', "\\": "\\"}


def _tokens(text):
    pos = 0
    while pos < len(text):
        m = _TOKEN.match(text, pos)
        if not m:
            raise ValueError(f"pbxproj: unreadable at {pos}")
        pos = m.end()
        if m.group(1) is not None:
            yield ("str", re.sub(r"\\(.)", lambda e: _ESCAPES.get(e.group(1), e.group(1)), m.group(1)))
        elif m.group(2) is not None:
            yield ("str", m.group(2))
        elif m.group(3) is not None:
            yield (m.group(3), None)


def parse(text):
    """The property list in `text` (the `// !$*UTF8*$!` header line is a comment)."""
    tokens = list(_tokens(text))
    pos = 0

    def value():
        nonlocal pos
        kind, v = tokens[pos]
        pos += 1
        if kind == "str":
            return v
        if kind == "{":
            out = {}
            while tokens[pos][0] != "}":
                key = value()
                assert tokens[pos][0] == "=", "pbxproj: expected ="
                pos += 1
                out[key] = value()
                if tokens[pos][0] == ";":
                    pos += 1
            pos += 1
            return out
        if kind == "(":
            out = []
            while tokens[pos][0] != ")":
                out.append(value())
                if tokens[pos][0] == ",":
                    pos += 1
            pos += 1
            return out
        raise ValueError(f"pbxproj: unexpected {kind}")

    return value()


FRAMEWORK_TYPES = {"com.apple.product-type.framework", "com.apple.product-type.library.static",
                   "com.apple.product-type.library.dynamic"}
IOS_HINT = re.compile(r"ios|iphone|mobile|ipad", re.I)
CONDITION = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


def builds_for_ios(filters):
    """Whether a file with these platform filters (none: every platform) is built for iOS."""
    return not filters or any(f in ("ios", "iphoneos") for f in filters)
OTHER_PLATFORM_HINT = re.compile(r"mac|watch|tv|vision|catalyst", re.I)


class Project:
    def __init__(self, pbx: Path, root: Path):
        self.pbx = pbx
        self.root = root
        self.base = pbx.parent.parent.relative_to(root)   # the folder holding the .xcodeproj
        data = parse(pbx.read_text(errors="replace"))
        self.objects = data["objects"]
        self.project = self.objects[data["rootObject"]]
        self.parents = {}
        for oid, obj in self.objects.items():
            for child in obj.get("children", []) if isinstance(obj, dict) else []:
                self.parents[child] = oid

    def obj(self, oid):
        return self.objects.get(oid, {})

    def path_of(self, oid):
        """The repository-relative path of a file reference or group, or None outside the project's
        own tree (SDK, built products, absolute paths)."""
        parts = []
        while oid:
            o = self.obj(oid)
            tree = o.get("sourceTree", "<group>")
            if o.get("path"):
                parts.append(o["path"])
            if tree == "SOURCE_ROOT":
                break
            if tree != "<group>":
                return None
            oid = self.parents.get(oid)
        # Normalized: a file a group reaches through `..` (a group at `Sources`, a file at
        # `../Shared/X.swift`) must match the folder walk's `Shared/X.swift`, or the sweep leaves it out.
        path = Path(os.path.normpath(self.base.joinpath(*reversed(parts)))) if parts else self.base
        return None if path.parts[:1] == ("..",) else path

    def build_setting(self, target, key):
        values = []
        for cid in self.obj(target.get("buildConfigurationList")).get("buildConfigurations", []):
            v = self.obj(cid).get("buildSettings", {}).get(key)
            if v:
                values.append(v if isinstance(v, str) else " ".join(v))
        if not values:
            for cid in self.obj(self.project.get("buildConfigurationList")).get("buildConfigurations", []):
                v = self.obj(cid).get("buildSettings", {}).get(key)
                if v:
                    values.append(v if isinstance(v, str) else " ".join(v))
        return " ".join(values)

    def setting_in(self, config_list, key, name="Debug"):
        """`key` in the configuration called `name` of a configuration list (the first one when
        none has that name), as words; None when it isn't set there."""
        configs = [self.obj(c) for c in self.obj(config_list).get("buildConfigurations", [])]
        config = next((c for c in configs if c.get("name") == name), configs[0] if configs else {})
        v = config.get("buildSettings", {}).get(key)
        if v is None:
            return None
        return v.split() if isinstance(v, str) else [w for item in v for w in item.split()]

    def compilation_conditions(self, target):
        """The conditions a Debug build of the target defines: its own, with the project's where it
        inherits them (or sets none)."""
        own = self.setting_in(target.get("buildConfigurationList"), "SWIFT_ACTIVE_COMPILATION_CONDITIONS")
        project = self.setting_in(self.project.get("buildConfigurationList"), "SWIFT_ACTIVE_COMPILATION_CONDITIONS") or []
        words = project if own is None else [w for x in own for w in (project if x == "$(inherited)" else [x])]
        out = []
        for w in words:
            if CONDITION.match(w) and w not in out:
                out.append(w)
        return out

    def regex_literals(self, target):
        """Whether a Debug build of the target parses bare `/.../` regex literals: its own
        `SWIFT_ENABLE_BARE_SLASH_REGEX`, else the project's where it inherits or sets none, else
        Xcode's default, which is on."""
        own = self.setting_in(target.get("buildConfigurationList"), "SWIFT_ENABLE_BARE_SLASH_REGEX")
        project = self.setting_in(self.project.get("buildConfigurationList"), "SWIFT_ENABLE_BARE_SLASH_REGEX")
        words = project if own is None else [w for x in own for w in ((project or []) if x == "$(inherited)" else [x])]
        words = [w.strip('"').upper() for w in words or []]
        return not words or words[-1] != "NO"

    def concurrency(self, target):
        """The concurrency defaults a Debug build of the target sets: whether its unannotated
        declarations are main-actor isolated (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`) and
        whether Approachable Concurrency is on (`SWIFT_APPROACHABLE_CONCURRENCY = YES`), each its
        own setting, else the project's where it inherits or sets none, else off as Xcode has it."""
        def last(key):
            own = self.setting_in(target.get("buildConfigurationList"), key)
            project = self.setting_in(self.project.get("buildConfigurationList"), key)
            words = project if own is None else [w for x in own for w in ((project or []) if x == "$(inherited)" else [x])]
            words = [w.strip('"').lower() for w in words or []]
            return words[-1] if words else None
        return {"main_actor": last("SWIFT_DEFAULT_ACTOR_ISOLATION") == "mainactor",
                "approachable": last("SWIFT_APPROACHABLE_CONCURRENCY") == "yes"}

    def targets(self):
        return [(tid, self.obj(tid)) for tid in self.project.get("targets", [])
                if self.obj(tid).get("isa") == "PBXNativeTarget"]

    def is_ios(self, target):
        sdk = self.build_setting(target, "SDKROOT")
        platforms = self.build_setting(target, "SUPPORTED_PLATFORMS")
        if "iphoneos" in sdk or "iphoneos" in platforms:
            return True
        if sdk or platforms:
            return False
        return bool(self.build_setting(target, "IPHONEOS_DEPLOYMENT_TARGET"))

    def swift_files(self, tid):
        """The Swift files the target compiles, repository-relative, or None if the project names
        a source the sweep cannot place (a file outside the tree)."""
        target = self.obj(tid)
        files = set()
        for phase in target.get("buildPhases", []):
            if self.obj(phase).get("isa") != "PBXSourcesBuildPhase":
                continue
            for bid in self.obj(phase).get("files", []):
                build_file = self.obj(bid)
                ref = build_file.get("fileRef")
                if not ref:
                    continue
                filters = build_file.get("platformFilters") or ([build_file["platformFilter"]] if build_file.get("platformFilter") else [])
                if not builds_for_ios(filters):
                    continue
                kind = self.obj(ref).get("isa")
                if kind == "PBXFileSystemSynchronizedRootGroup":
                    continue   # read below
                path = self.path_of(ref)
                if path is None:
                    return None
                if path.suffix == ".swift":
                    files.add(path)
                elif kind in ("PBXGroup", "PBXFileReference") and (self.root / path).is_dir():
                    files.update(p.relative_to(self.root) for p in (self.root / path).rglob("*.swift"))
        owned = set(target.get("fileSystemSynchronizedGroups", []))
        for gid, group in self.objects.items():
            if not isinstance(group, dict) or group.get("isa") != "PBXFileSystemSynchronizedRootGroup":
                continue
            folder = self.path_of(gid)
            if folder is None:
                continue
            listed, other_platforms = set(), set()
            for eid in group.get("exceptions", []):
                exception = self.obj(eid)
                if exception.get("target") == tid:
                    listed.update(exception.get("membershipExceptions", []))
                    filters = exception.get("platformFiltersByRelativePath", {})
                    other_platforms.update(f for f, platforms in filters.items() if not builds_for_ios(platforms))
            if gid in owned:
                for p in (self.root / folder).rglob("*.swift"):
                    rel = p.relative_to(self.root / folder).as_posix()
                    if rel not in listed and rel not in other_platforms:
                        files.add(p.relative_to(self.root))
            else:
                files.update(folder / f for f in listed
                             if f.endswith(".swift") and f not in other_platforms and (self.root / folder / f).is_file())
        return files

    def dependencies(self, tid):
        out = []
        for did in self.obj(tid).get("dependencies", []):
            dep = self.obj(did).get("target")
            if dep and self.obj(dep).get("isa") == "PBXNativeTarget":
                out.append(dep)
        return out


def _app_target(root: Path, pbx_files, ios_only=False):
    """The project and target id of the application likeliest the iOS app, or None."""
    candidates = []
    for pbx in pbx_files:
        try:
            project = Project(pbx, root)
        except Exception:
            continue
        for tid, target in project.targets():
            if target.get("productType") != "com.apple.product-type.application":
                continue
            name = target.get("name", "")
            ios = project.is_ios(target)
            if ios_only and not ios:
                continue
            # The project nearest the repository's root is the app's; one deeper in is a vendored
            # library's example (OldOS carries MailCore2's test-ios app five folders down).
            depth = len(pbx.relative_to(root).parts) if pbx.is_relative_to(root) else 99
            score = (0 if ios else 1, depth, 0 if IOS_HINT.search(name) else 1,
                     1 if OTHER_PLATFORM_HINT.search(name) else 0, len(name))
            candidates.append((score, str(pbx), tid, project))
    if not candidates:
        return None
    _, _, tid, project = min(candidates, key=lambda c: (c[0], c[1]))
    return project, tid


# What scripts/assets.py reads itself, or a build doesn't copy as it is: left out of the resources.
_NOT_COPIED = {".xcassets", ".xcstrings", ".lproj", ".storyboard", ".xib", ".swift", ".h", ".m", ".mm", ".c",
               ".cpp", ".entitlements", ".xcdatamodeld", ".xcdatamodel", ".intentdefinition", ".xctestplan",
               ".xcconfig", ".docc", ".metal"}


def _settings(project, target, name="Debug"):
    """The build settings of the target's configuration called `name` over the project's."""
    out = {}
    for config_list in (project.project.get("buildConfigurationList"), target.get("buildConfigurationList")):
        configs = [project.obj(c) for c in project.obj(config_list).get("buildConfigurations", [])]
        config = next((c for c in configs if c.get("name") == name), configs[0] if configs else {})
        for key, value in config.get("buildSettings", {}).items():
            out[key] = value if isinstance(value, str) else " ".join(v for v in value if v != "$(inherited)")
    return out


_VARIABLE = re.compile(r"\$[({]([A-Za-z0-9_]+)(?::[^)}]*)?[)}]")


def app_bundle(root: Path, pbx_files):
    """For running the iOS app: its Info dictionary as Xcode writes it into the app (its Info.plist
    with the `$(...)` build settings filled in, and the `INFOPLIST_KEY_` settings Xcode generates
    keys from) and its bundle resources (the files of its Resources build phase and of the folders
    it synchronises), as (source path, path in the bundle) pairs, less what scripts/assets.py
    reads itself (catalogs) and sources. Its string tables are resources too: a `<lang>.lproj`
    folder's `.strings` and `.stringsdict` at `<lang>.lproj/` in the bundle, as Xcode flattens
    them, and a string catalog at the top, which the page reads as it is (Thunderbird's welcome
    screen showed its keys, "onboarding_welcome_text", with no table in the bundle). None when no
    project says."""
    import plistlib
    found = _app_target(root, pbx_files, ios_only=False)
    if not found:
        return None
    project, tid = found
    target = project.obj(tid)
    settings = _settings(project, target)
    name = target.get("name", "App")
    settings.setdefault("TARGET_NAME", name)
    settings.setdefault("PRODUCT_NAME", "$(TARGET_NAME)")
    settings.setdefault("EXECUTABLE_NAME", "$(PRODUCT_NAME)")
    settings.setdefault("PRODUCT_MODULE_NAME", "$(PRODUCT_NAME)")
    settings.setdefault("DEVELOPMENT_LANGUAGE", "en")
    settings.setdefault("PRODUCT_BUNDLE_PACKAGE_TYPE", "APPL")
    settings.setdefault("SRCROOT", str(root / project.base))
    settings.setdefault("PROJECT_DIR", "$(SRCROOT)")

    def expand(value, depth=0):
        if not isinstance(value, str) or depth > 6:
            return value
        out = _VARIABLE.sub(lambda m: settings.get(m.group(1), ""), value)
        return out if out == value else expand(out, depth + 1)

    info = {}
    plist = expand(settings.get("INFOPLIST_FILE", "")).strip('"')
    if plist:
        path = Path(plist) if Path(plist).is_absolute() else root / project.base / plist
        try:
            info = plistlib.loads(path.read_bytes())
        except Exception:
            info = {}

    def clean(value):
        if isinstance(value, str):
            return expand(value)
        if isinstance(value, bool) or isinstance(value, (int, float)):
            return value
        if isinstance(value, list):
            return [v for v in (clean(x) for x in value) if v is not None]
        if isinstance(value, dict):
            return {k: v for k, v in ((k, clean(x)) for k, x in value.items()) if v is not None}
        return None   # dates and data: not JSON

    info = clean(info) if isinstance(info, dict) else {}
    for key, value in settings.items():
        if key.startswith("INFOPLIST_KEY_") and key[len("INFOPLIST_KEY_"):] not in info:
            value = expand(value).strip('"')
            info[key[len("INFOPLIST_KEY_"):]] = {"YES": True, "NO": False}.get(value, value)
    standard = {"CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)", "CFBundleName": "$(PRODUCT_NAME)",
                "CFBundleExecutable": "$(EXECUTABLE_NAME)", "CFBundleShortVersionString": "$(MARKETING_VERSION)",
                "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)", "CFBundleDevelopmentRegion": "$(DEVELOPMENT_LANGUAGE)",
                "CFBundlePackageType": "$(PRODUCT_BUNDLE_PACKAGE_TYPE)", "CFBundleInfoDictionaryVersion": "6.0"}
    for key, value in standard.items():
        if not info.get(key):
            value = expand(value).strip('"')
            if value:
                info[key] = value

    resources = []
    def table(path: Path):
        """Where a string table goes in the bundle, or None for any other file."""
        if path.suffix == ".xcstrings":
            return path.name
        if path.suffix in (".strings", ".stringsdict") and path.parent.suffix == ".lproj":
            return f"{path.parent.name}/{path.name}"
        return None
    def add_tables(folder: Path):
        for f in sorted((root / folder).rglob("*")):
            dest = table(f)
            if f.is_file() and dest:
                resources.append((f.relative_to(root).as_posix(), dest))
    def add(path: Path, inside=""):
        if table(path) and (root / path).is_file():
            resources.append((path.as_posix(), table(path)))
            return
        if path.suffix == ".lproj" and (root / path).is_dir():
            add_tables(path)
            return
        if path.suffix in _NOT_COPIED or path.name == "Info.plist" or path.name.startswith(".") or not (root / path).exists():
            return
        if (root / path).is_dir():
            for f in sorted((root / path).rglob("*")):
                rel = f.relative_to(root / path)
                if f.is_file() and not any(p.suffix in _NOT_COPIED for p in [rel, *rel.parents]) and not f.name.startswith("."):
                    resources.append((f.relative_to(root).as_posix(), f"{inside}{path.name}/{rel.as_posix()}"))
                elif f.is_file() and table(f):
                    # Inside a folder that is copied whole (a Settings.bundle), where it stays.
                    resources.append((f.relative_to(root).as_posix(), f"{inside}{path.name}/{rel.as_posix()}"))
        else:
            resources.append((path.as_posix(), f"{inside}{path.name}"))
    for phase in target.get("buildPhases", []):
        if project.obj(phase).get("isa") != "PBXResourcesBuildPhase":
            continue
        for bid in project.obj(phase).get("files", []):
            ref = project.obj(bid).get("fileRef")
            kind = project.obj(ref).get("isa") if ref else None
            if not ref or kind == "PBXFileSystemSynchronizedRootGroup":
                continue
            path = project.path_of(ref)
            if path is None:
                continue
            if kind == "PBXVariantGroup":
                # A localised file: one child per language, each in its `.lproj` folder.
                for child in project.obj(ref).get("children", []):
                    child_path = project.path_of(child)
                    if child_path is not None and table(child_path) and (root / child_path).is_file():
                        resources.append((child_path.as_posix(), table(child_path)))
                continue
            if kind == "PBXGroup":
                for child in project.obj(ref).get("children", []):
                    child_path = project.path_of(child)
                    if child_path is not None:
                        add(child_path)
            else:
                add(path)
    # A folder Xcode 16 synchronises: every file in it that isn't a source is a resource, at the
    # bundle's top level, less the target's membership exceptions.
    owned = set(target.get("fileSystemSynchronizedGroups", []))
    for gid in owned:
        folder = project.path_of(gid)
        if folder is None or not (root / folder).is_dir():
            continue
        listed = set()
        for eid in project.obj(gid).get("exceptions", []):
            exception = project.obj(eid)
            if exception.get("target") == tid:
                listed.update(exception.get("membershipExceptions", []))
        for f in sorted((root / folder).rglob("*")):
            rel = f.relative_to(root / folder)
            if (f.is_file() and rel.as_posix() not in listed and f.name != "Info.plist" and not f.name.startswith(".")
                    and not any(p.suffix in _NOT_COPIED for p in [rel, *rel.parents])):
                resources.append((f.relative_to(root).as_posix(), f.name))
            elif (f.is_file() and rel.as_posix() not in listed and table(f)
                    and not any(p.suffix == ".bundle" for p in rel.parents)):
                resources.append((f.relative_to(root).as_posix(), table(f)))
    seen, unique = set(), []
    for source, dest in resources:
        if dest not in seen:
            seen.add(dest)
            unique.append((source, dest))
    return {"target": name, "project": project.base.as_posix(), "info": info, "resources": unique}


def app_target_files(root: Path, pbx_files, ios_only=False):
    """The iOS app target's name, its Swift files (and those of the frameworks it builds), the
    folder holding its project, its Debug compilation conditions, whether its Debug build
    parses bare-slash regex literals and its concurrency defaults, from the project whose
    application is likeliest the iOS app; None when no project says (or, with `ios_only`, when
    none builds an iOS application)."""
    candidates = []
    for pbx in pbx_files:
        try:
            project = Project(pbx, root)
        except Exception:
            continue
        for tid, target in project.targets():
            if target.get("productType") != "com.apple.product-type.application":
                continue
            name = target.get("name", "")
            ios = project.is_ios(target)
            if ios_only and not ios:
                continue
            score = (0 if ios else 1, 0 if IOS_HINT.search(name) else 1,
                     1 if OTHER_PLATFORM_HINT.search(name) else 0, len(name))
            candidates.append((score, str(pbx), tid, project))
    if not candidates:
        return None
    _, _, tid, project = min(candidates, key=lambda c: (c[0], c[1]))
    files, seen, todo = set(), set(), [tid]
    while todo:
        t = todo.pop()
        if t in seen:
            continue
        seen.add(t)
        if t != tid and project.obj(t).get("productType") not in FRAMEWORK_TYPES:
            continue
        own = project.swift_files(t)
        if own is None:
            return None
        files |= own
        todo.extend(project.dependencies(t))
    if not files:
        return None
    return (project.obj(tid).get("name", ""), {f.as_posix() for f in files}, project.base,
            project.compilation_conditions(project.obj(tid)), project.regex_literals(project.obj(tid)),
            project.concurrency(project.obj(tid)))
