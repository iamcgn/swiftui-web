#!/usr/bin/env python3
"""Renders every tracking output from the two data files (decision 0016): Docs/TODO.md from
Docs/todo.json, and from Docs/support.json the full support matrix and the landing and progress
pages' data. Validates the data first (unique ids, known enum values, referenced paths that
exist, a framework per support section, a fixture or a reason per row that does something) so a
bad edit fails here and not on a page. Edit the JSON, never the outputs.

Only Docs/TODO.md is committed, and `--check` (CI) fails when it is stale. The pages' data
(SupportData.swift, ProgressData.swift) and the full matrix (Docs/support-matrix.full.md) are
build outputs, written by scripts/build-wasm.sh before it builds those pages and ignored by git:
each wrote a line per support row and the day of the last edit, so two pull requests that
touched rows next to each other, or support.json on different days, conflicted in them even
where support.json itself merged (Dec 28). The day the data was last edited comes from git."""
import fnmatch, json, pathlib, re, sys
from collections import Counter, OrderedDict

root = pathlib.Path(__file__).resolve().parent.parent
todo_path = root / "Docs/todo.json"
support_path = root / "Docs/support.json"
PROGRESS_URL = "https://iamcgn.github.io/swiftui-web/progress/"
todo_md = root / "Docs/TODO.md"
matrix_md = root / "Docs/support-matrix.full.md"
landing_swift = root / "Examples/Landing/Sources/Landing/SupportData.swift"
progress_swift = root / "Examples/Progress/Sources/Progress/ProgressData.swift"
goldens = root / "Fixtures/Goldens"

FRAMEWORKS = ["Site", "Interop", "SwiftUI", "UIKit", "Platform"]
SUPPORT_FRAMEWORKS = ["SwiftUI", "UIKit", "Interop"]
PRIORITIES = OrderedDict(next="Next (Phase 8, in order)", soon="Soon (the gap sweep)",
                         later="Later (needs a decision, a subsystem or a platform)")
STATUSES = ["planned", "in-progress", "done", "wontfix"]
KINDS = ["missing", "accepted", "approximate", "verify", "infra"]
STATUS_MARK = {"planned": "☐", "in-progress": "◐", "done": "☑", "wontfix": "✕"}
SUPPORT_STATUSES = OrderedDict(full="✅", partial="🟢", approximate="🟡", stub="🟠", missing="❌")
SUPPORT_MEANING = OrderedDict(full="API complete, fixtures pass exact layout and pixel checks",
                              partial="Common usage works; listed gaps",
                              approximate="Works but rendering knowingly differs (e.g. SF Symbols substitute)",
                              stub="Compiles, no behaviour", missing="Not implemented")
# Fixture prefixes that have no golden by design: the gallery shows them, a probe or a test checks them.
GOLDENLESS = ("probe/", "demo/")


def fail(message):
    print(f"gen-progress: {message}", file=sys.stderr)
    sys.exit(1)


def fixture_names():
    """Every fixture name declared in the sources (SwiftUI and UIKit)."""
    names = set()
    for folder in (root / "Fixtures/Sources", root / "Fixtures/UIKit"):
        for path in folder.rglob("*.swift"):
            names.update(re.findall(r'(?:Fixture|renamed)\("([a-z0-9/-]+)"', path.read_text()))
    return names


def load_todo():
    data = json.loads(todo_path.read_text())
    items = data["items"]
    ids = Counter(item["id"] for item in items)
    duplicates = [i for i, n in ids.items() if n > 1]
    if duplicates:
        fail(f"duplicate ids: {duplicates}")
    for item in items:
        for key in ("id", "framework", "area", "title", "detail", "kind", "priority", "status"):
            if key not in item:
                fail(f"{item.get('id', '?')}: missing `{key}`")
        if item["framework"] not in FRAMEWORKS:
            fail(f"{item['id']}: unknown framework {item['framework']!r}")
        if item["priority"] not in PRIORITIES:
            fail(f"{item['id']}: unknown priority {item['priority']!r}")
        if item["status"] not in STATUSES:
            fail(f"{item['id']}: unknown status {item['status']!r}")
        if item["kind"] not in KINDS:
            fail(f"{item['id']}: unknown kind {item['kind']!r}")
        if item["status"] == "done" and not item.get("done"):
            fail(f"{item['id']}: done items carry the date in `done`")
        for ref in item.get("refs", []):
            if not (root / ref).exists():
                fail(f"{item['id']}: ref {ref} does not exist")
    return data


def edited_day(path):
    """The day `path` was last edited: today while it has uncommitted changes, else its last
    commit's day (in a shallow clone, the checked-out commit's), else today without git."""
    import datetime, subprocess
    today = datetime.date.today().isoformat()
    try:
        rel = str(path.relative_to(root))
        dirty = subprocess.run(["git", "-C", str(root), "status", "--porcelain", "--", rel], capture_output=True, text=True, check=True).stdout.strip()
        if dirty:
            return today
        day = subprocess.run(["git", "-C", str(root), "log", "-1", "--format=%cs", "--", rel], capture_output=True, text=True, check=True).stdout.strip()
        return day if re.fullmatch(r"\d{4}-\d{2}-\d{2}", day) else today
    except (OSError, subprocess.CalledProcessError, ValueError):
        return today


def load_support():
    data = json.loads(support_path.read_text())
    data["generated"] = edited_day(support_path)
    declared = fixture_names()
    for section in data["sections"]:
        if section.get("framework") not in SUPPORT_FRAMEWORKS:
            fail(f"section {section.get('title')!r}: `framework` must be one of {SUPPORT_FRAMEWORKS}")
        for entry in section["entries"]:
            if entry.get("status") not in SUPPORT_STATUSES:
                fail(f"{entry.get('api')!r}: unknown status {entry.get('status')!r}")
            # A row whose reachable part is complete and whose rest no browser or desktop app can
            # reach is full with a stub for that rest (Corey, 2027-01-01): `stubbed` names what.
            if "stubbed" in entry and (entry["status"] != "full" or not str(entry["stubbed"]).strip()):
                fail(f"{entry['api']!r}: `stubbed` names what is a stub only, on a full row")
            fixtures = entry.get("fixtures", [])
            if entry["status"] != "missing" and not fixtures and not entry.get("noFixture"):
                fail(f"{entry['api']!r}: a row that does something names its fixtures or says in `noFixture` why none can exist")
            for fixture in fixtures:
                if "*" in fixture:
                    if not fnmatch.filter(declared, fixture):
                        fail(f"{entry['api']!r}: no fixture matches {fixture}")
                elif fixture.startswith(GOLDENLESS):
                    if fixture not in declared:
                        fail(f"{entry['api']!r}: fixture {fixture} is not declared in the sources")
                elif not (goldens / fixture).is_dir():
                    fail(f"{entry['api']!r}: fixture {fixture} has no golden under Fixtures/Goldens")
    return data


def render_todo(data):
    items = data["items"]
    open_items = [i for i in items if i["status"] in ("planned", "in-progress")]
    done_items = sorted((i for i in items if i["status"] == "done"), key=lambda i: i["done"], reverse=True)
    wontfix = [i for i in items if i["status"] == "wontfix"]
    out = ["# What is next", "",
           "Generated from `Docs/todo.json` by `scripts/gen-progress.py`; edit the JSON, not this file. "
           "The same data is shown on the progress page. Priorities: **next** is Phase 8 of "
           "`Docs/ROADMAP.md` in order, **soon** the gap sweep after it (what ordinary apps hit), "
           "**later** what needs a decision, a subsystem or a platform that does not exist yet. "
           "Kinds: *missing* (no API), *accepted* (compiles, no behaviour), *approximate* (behaves, pixels "
           "or motion differ), *verify* (behaves, never measured against Apple), *infra* (tooling, docs, site). "
           "Marks: ☐ planned, ◐ in progress, ☑ done, ✕ a documented non-goal.", ""]
    # No totals here: every pull request that touched an item changed the same totals rows, so any
    # two of them conflicted (Dec 27). The progress page adds them up from the items instead.
    out += [f"The counts per framework and priority are on the [progress page]({PROGRESS_URL}).", ""]
    for priority, heading in PRIORITIES.items():
        out += [f"## {heading}", ""]
        for framework in FRAMEWORKS:
            rows = [i for i in open_items if i["priority"] == priority and i["framework"] == framework]
            if not rows:
                continue
            out += [f"### {framework}", ""]
            for item in rows:
                refs = ", ".join(f"[{pathlib.Path(r).name}]({r})" for r in item.get("refs", []))
                out.append(f"- {STATUS_MARK[item['status']]} **{item['title']}** `{item['id']}` · {item['area']} · {item['kind']}  ")
                out.append(f"  {item['detail']}" + (f" ({refs})" if refs else ""))
            out.append("")
    if done_items:
        out += ["## Landed", ""]
        for item in done_items:
            out.append(f"- ☑ {item['done']} **{item['title']}** `{item['id']}` · {item['framework']} · {item['area']}")
        out.append("")
    if wontfix:
        out += ["## Non-goals", ""]
        for item in wontfix:
            out.append(f"- ✕ **{item['title']}** `{item['id']}` · {item['framework']}: {item['detail']}")
        out.append("")
    return "\n".join(out)


def render_matrix(data):
    out = ["# Support matrix", "",
           f"Generated from `Docs/support.json` (last edited {data['generated']}) by `scripts/gen-progress.py`; edit the JSON, not this file. "
           "Anything not listed is not implemented. Every row that does something names the fixtures that prove it "
           "(`Fixtures/Goldens/<name>`; `demo/` and `probe/` fixtures have no golden and are checked by a probe or a test), "
           "or says why none can exist.", "",
           f"The totals per framework and status are on the [progress page]({PROGRESS_URL}).", "",
           "| Status | Meaning |", "|---|---|"]
    out += [f"| {icon} {status} | {SUPPORT_MEANING[status]} |" for status, icon in SUPPORT_STATUSES.items()]
    out.append("")
    out.append("A full row \"with a stub for\" something does everything a browser can reach; the rest is a stub "
               "that keeps the API, answers as a device without the feature does, and warns once in the console.")
    # No totals table: every pull request that added a row changed the same totals rows, so any two
    # of them conflicted (Dec 27). The progress page and the landing page add them up from the rows.
    out.append("")
    for fw in SUPPORT_FRAMEWORKS:
        for section in data["sections"]:
            if section["framework"] != fw:
                continue
            out += [f"## {section['title']}", "", "| API | Status | Notes | Fixtures |", "|---|---|---|---|"]
            for e in section["entries"]:
                proof = ", ".join(e.get("fixtures", [])) or (f"— {e['noFixture']}" if e.get("noFixture") else "")
                status = f"{SUPPORT_STATUSES[e['status']]} {e['status']}" + (f", with a stub for {e['stubbed']}" if e.get("stubbed") else "")
                out.append(f"| `{e['api']}` | {status} | {e.get('notes', '')} | {proof} |")
            out.append("")
    return "\n".join(out)


def render_landing(support):
    """The landing page's summary: one line per support row (framework, status, API) that the page
    adds up when it first needs the counts. Generated totals made every two pull requests that added
    rows conflict (Dec 27); a line per row only conflicts when two add rows next to each other. The
    full matrix lives on the progress page since 2026-09-18, which keeps the landing bundle light."""
    def clean(text):
        return str(text).replace("\t", " ").replace("\n", " ")
    rows = [f"{s['framework']}\t{e['status']}\t{clean(e['api'])}" for s in support["sections"] for e in s["entries"]]
    blob = "\n".join(rows).replace("\\", "\\\\").replace('"""', '\\"\\"\\"')
    names = ", ".join(f'"{fw}"' for fw in SUPPORT_FRAMEWORKS)
    return f'''// Generated by scripts/gen-progress.py from Docs/support.json (last edited {support['generated']}); do not edit.
// The support matrix's rows for the landing page's counts; the full matrix is the progress page's.

enum SupportStatus: String, CaseIterable {{
    case full, partial, approximate, stub, missing

    var title: String {{
        switch self {{
        case .full: return "Full"
        case .partial: return "Partial"
        case .approximate: return "Approximate"
        case .stub: return "Stub"
        case .missing: return "Missing"
        }}
    }}

    var meaning: String {{
        switch self {{
        case .full: return "API complete; fixtures pass exact layout and pixel checks"
        case .partial: return "Common usage works; listed gaps"
        case .approximate: return "Works but rendering knowingly differs"
        case .stub: return "Compiles, no behaviour"
        case .missing: return "Not implemented yet"
        }}
    }}
}}

struct SupportFramework: Identifiable {{
    let name: String
    let counts: [SupportStatus: Int]
    var id: String {{ name }}
    var total: Int {{ counts.values.reduce(0, +) }}
}}

enum SupportData {{
    static let generated = "{support['generated']}"
    static let frameworkNames = [{names}]
    /// One line per row of Docs/support.json, in its order: framework, status and API, tab-separated.
    static let rowsBlob = """
{blob}
"""
    /// (framework, status) for every row, parsed on first use.
    static let rows: [(framework: String, status: SupportStatus)] = rowsBlob.split(separator: "\\n").compactMap {{ line in
        let fields = line.split(separator: "\\t", omittingEmptySubsequences: false)
        guard fields.count >= 2, let status = SupportStatus(rawValue: String(fields[1])) else {{ return nil }}
        return (String(fields[0]), status)
    }}
    static let counts: [SupportStatus: Int] = rows.reduce(into: [:]) {{ $0[$1.status, default: 0] += 1 }}
    static var total: Int {{ rows.count }}
    static let frameworks: [SupportFramework] = frameworkNames.map {{ name in
        SupportFramework(name: name, counts: rows.filter {{ $0.framework == name }}.reduce(into: [:]) {{ $0[$1.status, default: 0] += 1 }})
    }}
}}
'''


def render_progress(support, todo):
    """The progress page's data (Examples/Progress): two tab-separated blobs parsed on first use,
    one row per support entry and one per todo item, plus the dates the data was edited."""
    def clean(text):
        return str(text).replace("\t", " ").replace("\n", " ")
    rows = []
    for section in support["sections"]:
        for e in section["entries"]:
            rows.append("\t".join([section["framework"], clean(section["title"]), e["status"], clean(e["api"]), clean(e.get("notes", "")),
                                   "|".join(e.get("fixtures", [])), clean(e.get("noFixture", ""))]))
    items = []
    for item in todo["items"]:
        items.append("\t".join([item["id"], item["framework"], clean(item["area"]), item["priority"], item["status"], item["kind"],
                                clean(item["title"]), clean(item["detail"]), item.get("done", ""), "|".join(item.get("refs", []))]))
    edited = max([support["generated"]] + [i["done"] for i in todo["items"] if i.get("done")])
    def literal(lines):
        return "\n".join(lines).replace("\\", "\\\\").replace('"""', '\\"\\"\\"')
    return f'''// Generated by scripts/gen-progress.py from Docs/support.json and Docs/todo.json; do not edit.
// The progress page's data as tab-separated blobs parsed on first use (large array literals
// compile into code on wasm and bloat the binary): one line per support row and per todo item.

enum ProgressData {{
    /// The day the data was last edited (support.json's last commit, or the newest `done` date).
    static let edited = "{edited}"
    static let supportBlob = """
{literal(rows)}
"""
    static let todoBlob = """
{literal(items)}
"""
}}
'''


def main():
    check = "--check" in sys.argv
    todo = load_todo()
    support = load_support()
    committed = {todo_md: render_todo(todo)}
    built = {matrix_md: render_matrix(support), landing_swift: render_landing(support),
             progress_swift: render_progress(support, todo)}
    if check:
        stale = [path for path, text in committed.items() if not path.exists() or path.read_text() != text]
        if stale:
            fail("stale outputs, run scripts/gen-progress.py: " + ", ".join(str(p.relative_to(root)) for p in stale))
        print("gen-progress: data valid, Docs/TODO.md current")
        return
    for path, text in {**committed, **built}.items():
        if not path.exists() or path.read_text() != text:
            path.write_text(text)
            print(f"wrote {path.relative_to(root)}")


if __name__ == "__main__":
    main()
