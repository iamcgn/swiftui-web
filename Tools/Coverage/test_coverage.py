#!/usr/bin/env python3
"""Fixtures for the coverage tools: `python3 -I Tools/Coverage/test_coverage.py`.

surface.py infers an associated type (`Body`, `Iterator`) only for a type that conforms to a
protocol declaring it, report.py says which branches of `#if os(iOS)` the shards built, and
sweep.py imports Core Text implicitly for a file that calls it importing only UIKit.
"""
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import report  # noqa: E402
import surface  # noqa: E402
import sweep  # noqa: E402
import xcodeproj  # noqa: E402


def symbol(pid, path, kind):
    return {"identifier": {"precise": pid}, "pathComponents": path, "kind": {"identifier": f"swift.{kind}"},
            "accessLevel": "public"}


def graph(symbols, relationships):
    return {"module": {"name": "SwiftUIWebCore"}, "symbols": symbols, "relationships": relationships}


def keys(g):
    with tempfile.TemporaryDirectory() as folder:
        Path(folder, "SwiftUIWebCore.symbols.json").write_text(json.dumps(g))
        return set(surface.collect(Path(folder), apple=False, group_by_folder=False)["all"])


class InferredAssociatedTypes(unittest.TestCase):
    def test_a_body_without_a_conformance_infers_nothing(self):
        got = keys(graph([symbol("s:Example", ["Example"], "struct"), symbol("s:Example.body", ["Example", "body"], "property"),
                          symbol("s:Example.make", ["Example", "makeIterator()"], "method")], []))
        self.assertNotIn("Example.Body", got)
        self.assertNotIn("Example.Iterator", got)

    def test_a_view_infers_its_body(self):
        got = keys(graph([symbol("s:View", ["View"], "protocol"), symbol("s:View.Body", ["View", "Body"], "associatedtype"),
                          symbol("s:Card", ["Card"], "struct"), symbol("s:Card.body", ["Card", "body"], "property")],
                         [{"kind": "conformsTo", "source": "s:Card", "target": "s:View"}]))
        self.assertIn("Card.Body", got)

    def test_a_refinement_and_the_standard_library_count(self):
        got = keys(graph([symbol("s:View", ["View"], "protocol"), symbol("s:View.Body", ["View", "Body"], "associatedtype"),
                          symbol("s:Fancy", ["FancyView"], "protocol"),
                          symbol("s:Card", ["Card"], "struct"), symbol("s:Card.body", ["Card", "body"], "property"),
                          symbol("s:List", ["Items"], "struct"), symbol("s:List.make", ["Items", "makeIterator()"], "method")],
                         [{"kind": "inheritsFrom", "source": "s:Fancy", "target": "s:View"},
                          {"kind": "conformsTo", "source": "s:Card", "target": "s:Fancy"},
                          {"kind": "conformsTo", "source": "s:List", "target": "s:Sk", "targetFallback": "Swift.RandomAccessCollection"}]))
        self.assertIn("Card.Body", got)
        self.assertIn("Items.Iterator", got)


class NestedAliases(unittest.TestCase):
    def alias(self, pid, path, target_pid, target_name):
        s = symbol(pid, path, "typealias")
        s["declarationFragments"] = [{"kind": "keyword", "spelling": "typealias"}, {"kind": "text", "spelling": " "},
                                     {"kind": "identifier", "spelling": path[-1]}, {"kind": "text", "spelling": " = "},
                                     {"kind": "typeIdentifier", "spelling": target_name, "preciseIdentifier": target_pid}]
        return s

    def test_an_alias_reaches_the_members_of_its_type(self):
        got = keys(graph([symbol("s:Font", ["Font"], "struct"), self.alias("s:Font.TextStyle", ["Font", "TextStyle"], "s:FTS", "FontTextStyle"),
                          symbol("s:FTS", ["FontTextStyle"], "enum"), symbol("s:FTS.body", ["FontTextStyle", "body"], "enum.case"),
                          self.alias("s:FTS.Kind", ["FontTextStyle", "Kind"], "s:K", "StyleKind"),
                          symbol("s:K", ["StyleKind"], "enum"), symbol("s:K.big", ["StyleKind", "big"], "enum.case")],
                         [{"kind": "conformsTo", "source": "s:FTS", "target": "s:SH"}]))
        self.assertIn("Font.TextStyle.body", got)
        self.assertIn("Font.TextStyle.hash(into:)", got)
        self.assertIn("Font.TextStyle.Kind.big", got)

    def test_an_alias_of_an_underscored_type(self):
        got = keys(graph([symbol("s:Scope", ["Scope"], "struct"), self.alias("s:Scope.Font", ["Scope", "FontAttribute"], "s:_F", "_FontAttribute"),
                          symbol("s:_F", ["_FontAttribute"], "enum"), symbol("s:_F.name", ["_FontAttribute", "name"], "property")],
                         [{"kind": "conformsTo", "source": "s:_F", "target": "s:SQ"}]))
        self.assertIn("Scope.FontAttribute.name", got)
        self.assertIn("Scope.FontAttribute.==(_:_:)", got)
        self.assertNotIn("_FontAttribute.name", got)
        self.assertNotIn("_FontAttribute.==(_:_:)", got)

    def test_an_alias_to_another_module_or_a_generic_adds_nothing(self):
        generic = self.alias("s:Box.Values", ["Box", "Values"], "s:Sa", "Array")
        generic["declarationFragments"] += [{"kind": "text", "spelling": "<"}, {"kind": "typeIdentifier", "spelling": "Int", "preciseIdentifier": "s:Si"},
                                            {"kind": "text", "spelling": ">"}]
        got = keys(graph([symbol("s:Box", ["Box"], "struct"), generic, symbol("s:Sa", ["Array"], "struct"),
                          symbol("s:Sa.count", ["Array", "count"], "property"),
                          self.alias("s:Box.Number", ["Box", "Number"], "s:Si", "Int")], []))
        self.assertNotIn("Box.Values.count", got)
        self.assertEqual({k for k in got if k.startswith("Box.Number.")}, set())


class IosRewriteLabel(unittest.TestCase):
    def render(self, shards):
        with tempfile.TemporaryDirectory() as folder:
            files = []
            for i, shard in enumerate(shards):
                f = Path(folder, f"shard{i}.json")
                f.write_text(json.dumps({"batch": i, "deps": "ok", **shard, "apps": [
                    {"name": f"App{i}", "repo": "o/r", "sha": "0" * 40, "targets": [{"module": "A", "status": "ok", "errors": []}]}]}))
                files.append(str(f))
            md, js = Path(folder, "r.md"), Path(folder, "r.json")
            subprocess.run([sys.executable, "-I", str(HERE / "report.py"), "--sweep", *files, "--md", str(md), "--json", str(js)],
                           check=True, capture_output=True)
            return md.read_text(), json.loads(js.read_text())

    def test_each_mode_is_named(self):
        for shards, mode, words in (([{"ios": True}, {"ios": True}], "on", "compile their iOS branch"),
                                    ([{"ios": False}], "off", "compile their non-iOS branch"),
                                    ([{}], "unknown", "is unknown"),
                                    ([{"ios": True}, {"ios": False}, {}], "mixed", "Mixed modes")):
            md, data = self.render(shards)
            self.assertEqual(data["ios_rewrite"], mode)
            self.assertIn(words, md)
            if mode != "off":
                self.assertNotIn("compile their non-iOS branch", md)

    def test_the_helper_names_mixed_batches(self):
        mode, text = report.ios_rewrite([{"batch": 0, "ios": True}, {"batch": 1, "ios": False}, {"batch": 2, "ios": True}])
        self.assertEqual(mode, "mixed")
        self.assertIn("batches 0, 2 with the iOS rewrite", text)
        self.assertIn("batch 1 without it", text)


class NotBuiltModules(unittest.TestCase):
    def test_an_app_with_a_module_not_built_is_not_clean(self):
        with tempfile.TemporaryDirectory() as folder:
            f = Path(folder, "shard0.json")
            f.write_text(json.dumps({"batch": 0, "deps": "ok", "ios": True, "apps": [
                {"name": "Clean", "repo": "o/c", "sha": "0" * 40, "targets": [{"module": "A", "status": "ok", "errors": []}],
                 "left_out": ["Core: target ctemplate left out, only SwiftUIWeb's web version's stand-in depended on it"]},
                {"name": "Gap", "repo": "o/g", "sha": "1" * 40, "targets": [{"module": "B", "status": "ok", "errors": []}],
                 "not_built": [{"module": "SentryObjC", "why": "depends on SentryObjCCompat, which isn't built"}]}]}))
            md, js = Path(folder, "r.md"), Path(folder, "r.json")
            subprocess.run([sys.executable, "-I", str(HERE / "report.py"), "--sweep", str(f), "--md", str(md), "--json", str(js)],
                           check=True, capture_output=True)
            text, data = md.read_text(), json.loads(js.read_text())
        self.assertIn("| Clean |", text)
        clean = next(l for l in text.splitlines() if l.startswith("| Clean |"))
        gap = next(l for l in text.splitlines() if l.startswith("| Gap |"))
        self.assertIn("| compiles |", clean)
        self.assertIn("1 ok, 1 not built", gap)
        self.assertTrue(gap.rstrip().endswith("| 1 |"))
        self.assertEqual(data["not_built"], [{"app": "Gap", "module": "SentryObjC", "why": "depends on SentryObjCCompat, which isn't built"}])
        self.assertEqual(data["left_out"][0]["app"], "Clean")
        self.assertIn("Left out on purpose", text)


class FailedWithoutCountedErrors(unittest.TestCase):
    def test_a_module_that_failed_with_no_error_counted_is_not_built(self):
        with tempfile.TemporaryDirectory() as folder:
            f = Path(folder, "shard0.json")
            f.write_text(json.dumps({"batch": 0, "deps": "ok", "ios": True, "apps": [
                {"name": "Bird", "repo": "o/b", "sha": "2" * 40, "targets": [
                    {"module": "Core", "status": "ok", "errors": []},
                    {"module": "Bird", "status": "errors", "errors": [],
                     "outside": ["error: emit-module command failed with exit code 1 (use -v to see invocation)"]}]}]}))
            md, js = Path(folder, "r.md"), Path(folder, "r.json")
            subprocess.run([sys.executable, "-I", str(HERE / "report.py"), "--sweep", str(f), "--md", str(md), "--json", str(js)],
                           check=True, capture_output=True)
            text, data = md.read_text(), json.loads(js.read_text())
        row = next(l for l in text.splitlines() if l.startswith("| Bird |"))
        self.assertTrue(row.rstrip().endswith("| 1 |"), row)
        self.assertNotIn("| compiles |", row)
        self.assertEqual(data["not_built"][0]["module"], "Bird")
        self.assertIn("failed with no error counted: error: emit-module", data["not_built"][0]["why"])

    def test_errors_in_a_macro_expansion_are_counted(self):
        out = ("macro expansion @_ModelProperty:1:34: error: using '!' is not allowed here; perhaps '?' was intended?\n"
               "macro expansion @_ModelProperty:1:34: error: using '!' is not allowed here; perhaps '?' was intended?\n"
               "    3 | error: not a diagnostic\n")
        found = sweep.macro_errors(out, set())
        self.assertEqual(len(found), 1)
        self.assertEqual(found[0]["file"], "macro expansion @_ModelProperty")
        self.assertEqual(found[0]["line"], 1)


class AppStringTables(unittest.TestCase):
    """The app's string tables go with its resources, so a page shows its text, not its keys
    (Thunderbird's welcome screen read "onboarding_welcome_text")."""
    PBX = """// !$*UTF8*$!
{ archiveVersion = 1; objectVersion = 77; rootObject = R;
  objects = {
    R = { isa = PBXProject; mainGroup = G; targets = ( T ); buildConfigurationList = L; };
    G = { isa = PBXGroup; children = ( S, V ); sourceTree = "<group>"; };
    S = { isa = PBXFileSystemSynchronizedRootGroup; path = App; sourceTree = "<group>"; };
    V = { isa = PBXVariantGroup; children = ( VE, VD ); name = Legacy.strings; sourceTree = "<group>"; };
    VE = { isa = PBXFileReference; path = Old/en.lproj/Legacy.strings; sourceTree = "<group>"; };
    VD = { isa = PBXFileReference; path = Old/de.lproj/Legacy.strings; sourceTree = "<group>"; };
    VB = { isa = PBXBuildFile; fileRef = V; };
    P = { isa = PBXResourcesBuildPhase; files = ( VB ); };
    T = { isa = PBXNativeTarget; name = App; productType = "com.apple.product-type.application";
          buildPhases = ( P ); fileSystemSynchronizedGroups = ( S ); buildConfigurationList = L; };
    L = { isa = XCConfigurationList; buildConfigurations = ( C ); };
    C = { isa = XCBuildConfiguration; name = Debug; buildSettings = { SDKROOT = iphoneos; }; };
  };
}
"""

    def test_lproj_tables_and_catalogs_are_resources(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "App.xcodeproj").mkdir()
            (root / "App.xcodeproj" / "project.pbxproj").write_text(self.PBX)
            for rel, text in [("App/Main.swift", "@main struct A {}"), ("App/Localization/en.lproj/Localizable.strings", '"k" = "v";'),
                              ("App/Localization/fr.lproj/Localizable.strings", '"k" = "w";'), ("App/Localizable.xcstrings", "{}"),
                              ("App/Settings.bundle/en.lproj/Root.strings", '"t" = "T";'), ("App/data.json", "{}"),
                              ("Old/en.lproj/Legacy.strings", '"a" = "b";'), ("Old/de.lproj/Legacy.strings", '"a" = "c";')]:
                (root / rel).parent.mkdir(parents=True, exist_ok=True)
                (root / rel).write_text(text)
            bundle = xcodeproj.app_bundle(root, [root / "App.xcodeproj" / "project.pbxproj"])
        dests = {d for _, d in bundle["resources"]}
        for expected in ["en.lproj/Localizable.strings", "fr.lproj/Localizable.strings", "Localizable.xcstrings",
                         "en.lproj/Legacy.strings", "de.lproj/Legacy.strings", "data.json"]:
            self.assertIn(expected, dests)
        self.assertNotIn("en.lproj/Root.strings", dests)   # a Settings.bundle's table stays in it
        self.assertNotIn("Main.swift", dests)


class ImplicitCoreText(unittest.TestCase):
    def test_core_text_names_without_the_import(self):
        uses = "import UIKit\nlet line = CTLineCreateWithAttributedString(text)\nvar glyph: CGGlyph = 0\n"
        self.assertTrue(sweep.names_core_text_without_importing(uses))
        self.assertTrue(sweep.names_core_text_without_importing("let key = kCTFontAttributeName"))
        self.assertFalse(sweep.names_core_text_without_importing("import CoreText\n" + uses))
        self.assertFalse(sweep.names_core_text_without_importing("@preconcurrency import CoreText\n" + uses))
        # An app's own CT-named type, a member and a name in a longer word are not Core Text's.
        self.assertFalse(sweep.names_core_text_without_importing("final class CTButton {}\nlet x = a.CTFontSize\nlet y = myCGGlyph"))
        # Only the branch a wasm build compiles counts.
        self.assertFalse(sweep.names_core_text_without_importing("#if os(macOS)\nlet f = CTFontCreateWithName(n, 12, nil)\n#endif\n"))


class SystemLibxml2(unittest.TestCase):
    def module_map(self, text):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        Path(folder.name, "module.modulemap").write_text(text)
        return Path(folder.name)

    def test_kannas_libxml2_is_the_sdks(self):
        kanna = 'module libxml2 [system] {\n    link "xml2"\n    umbrella header "libxml2-kanna.h"\n    export *\n}\n'
        self.assertTrue(sweep.is_system_libxml2(self.module_map(kanna)))

    def test_another_module_name_or_library_is_not(self):
        self.assertFalse(sweep.is_system_libxml2(self.module_map('module CLibXML2 [system] {\n link "xml2"\n}\n')))
        self.assertFalse(sweep.is_system_libxml2(self.module_map('module libxml2 [system] {\n link "sqlite3"\n}\n')))
        self.assertFalse(sweep.is_system_libxml2(Path("/nonexistent-folder")))




class QualifiedCLibraryCalls(unittest.TestCase):
    def test_a_darwin_qualified_call_goes_through_foundation(self):
        text = "import SwiftUI\nextension CGFloat {\n    var acos: Angle { Darwin.acos(asDouble).radians }\n}"
        got = sweep.strip_imports(text, set())
        self.assertIn("Foundation.acos(asDouble)", got)
        # Each line keeps its number; the import comes last.
        self.assertEqual(got.split("\n")[2], "    var acos: Angle { Foundation.acos(asDouble).radians }")
        self.assertTrue(got.rstrip("\n").endswith("import Foundation // [sweep] the C library's functions"))

    def test_a_file_importing_foundation_gets_no_second_import(self):
        got = sweep.strip_imports("import Foundation\nlet x = Glibc.sqrt(2.0)", set())
        self.assertEqual(got, "import Foundation\nlet x = Foundation.sqrt(2.0)")

    def test_constants_and_other_modules_are_left_alone(self):
        text = "let c = MyDarwin.acos(1)\nlet m = Darwin.M_PI\nlet s = \"Darwin\""
        self.assertEqual(sweep.strip_imports(text, set()), text)

    def test_a_call_spelled_in_a_string_or_comment_is_left_alone(self):
        # Only the call in code goes through Foundation; the text the app shows keeps its words.
        text = 'import Foundation\nlet label = "Darwin.acos(1)" // Darwin.acos(x)\nlet x = Darwin.acos(1.0)'
        self.assertEqual(sweep.strip_imports(text, set()),
                         'import Foundation\nlet label = "Darwin.acos(1)" // Darwin.acos(x)\nlet x = Foundation.acos(1.0)')
        # A file whose only spelling is in a string gets no added import either.
        only = 'let label = "Darwin.acos(1)"'
        self.assertEqual(sweep.strip_imports(only, set()), only)


class SourceExcerptTests(unittest.TestCase):
    """--show prints a multi-line call whole, so its arguments say what the missing API takes."""

    def test_an_open_call_runs_on_until_it_closes(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "a.swift"
            path.write_text('let a = 1\nguard let s = API.get(\n    request: r, // (x\n    "a)b"\n) else { return }\nnext()\n')
            self.assertEqual(sweep.source_line(path, 1), "let a = 1")
            self.assertEqual(sweep.source_line(path, 2),
                             'guard let s = API.get( ⏎ request: r, // (x ⏎ "a)b" ⏎ ) else { return }')
            self.assertEqual(sweep.source_line(path, 40), "")


class AppModuleNameTests(unittest.TestCase):
    """The app target builds as the module its project names, so `Mlem.fullSizeUrl` resolves."""

    def test_the_target_name_is_the_module_xcode_would_build(self):
        self.assertEqual(sweep.app_module_name("Mlem", set()), "Mlem")
        self.assertEqual(sweep.app_module_name("Oscar°", set()), "Oscar_")
        self.assertEqual(sweep.app_module_name("My App", set()), "My_App")
        self.assertEqual(sweep.app_module_name("2048", set()), "_2048")

    def test_a_name_another_module_has_keeps_the_sweep_name(self):
        self.assertIsNone(sweep.app_module_name("", set()))
        self.assertIsNone(sweep.app_module_name("Charts", set()))
        self.assertIsNone(sweep.app_module_name("SwiftUI", set()))
        self.assertIsNone(sweep.app_module_name("Kingfisher", {"Kingfisher"}))


class ImplicitCLibrary(unittest.TestCase):
    """A file whose C library import covers Darwin and Glibc only gets the implicit Foundation
    import on wasm, which brings WASILibc (swift-nio-imap's FramingParser)."""
    framing = ("import NIOCore\n#if canImport(Darwin)\nimport Darwin\n#elseif canImport(Glibc)\nimport Glibc\n#endif\n"
               "let digits = Int(floor(log10(Float64(Int.max)))) + 1\n")

    def test_math_through_a_glibc_import_gets_wasilibc(self):
        self.assertTrue(sweep.names_foundation_without_importing(self.framing))

    def test_a_wasilibc_branch_or_foundation_keeps_its_own(self):
        wasi = self.framing.replace("#endif", "#elseif canImport(WASILibc)\nimport WASILibc\n#endif")
        self.assertFalse(sweep.names_foundation_without_importing(wasi))
        self.assertFalse(sweep.names_foundation_without_importing("import Foundation\n" + self.framing))

    def test_math_without_a_glibc_import_is_left_alone(self):
        self.assertFalse(sweep.names_foundation_without_importing("import SwiftUI\nlet r = sqrt(2.0)\n"))

    def test_math_in_a_package_file_with_no_c_library_import_gets_wasilibc(self):
        # Scan 53063868951: swift-nio-imap's FramingParser calls floor and log10 importing only NIO.
        bare = "import NIOCore\nlet digits = Int(floor(log10(Float64(Int.max)))) + 1\n"
        self.assertTrue(sweep.names_foundation_without_importing(bare, package=True))
        self.assertFalse(sweep.names_foundation_without_importing(bare))
        self.assertFalse(sweep.names_foundation_without_importing("import Foundation\n" + bare, package=True))


class BridgedPorts(unittest.TestCase):
    """Objective-C classes an app vendors and reaches through its bridging header (OldOS)."""

    def test_headers_the_bridging_header_reaches_name_their_web_versions(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "OldOS").mkdir()
            (root / "OldOS" / "OldOS-Bridging-Header.h").write_text(
                '#import "iCarousel.h"\n#import "Vendored.h"\n#import <UIKit/UIKit.h>\n')
            (root / "OldOS" / "Vendored.h").write_text('#include <XBCurlView/XBCurlView.h>\n')
            (root / "OldOS" / "DALinedTextView.h").write_text("@interface DALinedTextView : UITextView\n@end\n")
            self.assertEqual(sweep.bridged_ports(root), ["XBCurlView", "iCarousel"])
            # Scan 53040430143: OldOS's mail code found none of MailCore2's types, because its
            # bridging header names the library by its umbrella header, MailCore/MailCore.h.
            (root / "OldOS" / "Vendored.h").write_text('#include <XBCurlView/XBCurlView.h>\n#import <MailCore/MailCore.h>\n')
            self.assertEqual(sweep.bridged_ports(root), ["MailCore2", "XBCurlView", "iCarousel"])

    def test_an_app_without_a_bridging_header_gets_none(self):
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / "iCarousel.h").write_text("")
            self.assertEqual(sweep.bridged_ports(Path(d)), [])


class Batches(unittest.TestCase):
    def test_an_app_with_a_64_bit_int_shares_no_batch_with_the_others(self):
        def app(name, **more):
            return {"name": name, "sha": "0", "targets": [{"module": name}], **more}
        apps = [app("A"), app("B", int64=True), app("C"), app("D", int64=True), {"name": "E", "sha": None}]
        batches = sweep.make_batches(apps, 8)
        self.assertEqual([(b["apps"], b["int64"]) for b in batches], [(["A", "C"], False), (["B", "D"], True)])
        self.assertEqual([a["batch"] for a in apps], [0, 1, 0, 1, None])


class SourcePorts(unittest.TestCase):
    def test_a_port_target_reads_its_files_from_this_repository(self):
        # Scan 52937521249 read NIOSSL's files from swift-nio-ssl's clone, failed, and built
        # Thunderbird without any of its packages.
        work, root = Path("/tmp/corpus"), Path("/tmp/corpus/Thunderbird")
        port = {"module": "NIOSSL", "base": "_packages/swift-nio-ssl@x", "remote": "swift-nio-ssl@x", "port": True,
                "files": ["Packages/NIOSSLWeb/Sources/NIOSSL/TLSConfiguration.swift"]}
        self.assertEqual(sweep.target_base(port, work, root), sweep.REPO_ROOT)
        self.assertTrue((sweep.target_base(port, work, root) / port["files"][0]).is_file())
        clone = dict(port, port=False)
        self.assertEqual(sweep.target_base(clone, work, root), work / "_packages/swift-nio-ssl@x")
        self.assertEqual(sweep.target_base({"module": "IMAP"}, work, root), root)

    def test_a_port_file_is_rewritten_from_this_repository(self):
        # Scan 53040430143 stopped in rewrite_sources: it looked for NIOSSL's files in
        # swift-nio-ssl's clone, though prepare had copied them from this repository.
        work = Path("/tmp/corpus")
        where = {"app": "Thunderbird", "module": "NIOSSL", "file": "Packages/NIOSSLWeb/Sources/NIOSSL/TLSConfiguration.swift",
                 "base": "_packages/swift-nio-ssl@x", "package": "swift-nio-ssl", "port": True}
        self.assertEqual(sweep.mapped_source(where, work, "Thunderbird"), sweep.REPO_ROOT / where["file"])
        self.assertTrue(sweep.mapped_source(where, work, "Thunderbird").is_file())
        clone = {k: v for k, v in where.items() if k != "port"}
        self.assertEqual(sweep.mapped_source(clone, work, "Thunderbird"), work / "_packages/swift-nio-ssl@x" / where["file"])
        self.assertEqual(sweep.mapped_source({"app": "Thunderbird", "file": "App.swift"}, work, "Thunderbird"), work / "Thunderbird/App.swift")

    def test_a_vendored_mailcore2_is_swiftuiwebs_web_version(self):
        # Scan 53098231006: OldOS vendors mailcore2 with its own Package.swift, whose target
        # MailCore is Objective-C++ over ctemplate, libetpan and tidy. The sweep built it as an
        # empty module, and the app's 108 uses of MCOIMAPSession and the rest found nothing.
        import tempfile
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "mailcore2/src").mkdir(parents=True)
            (root / "mailcore2/src/MCOIMAPSession.h").write_text("@interface MCOIMAPSession @end\n")
            for lib in ("ctemplate", "libetpan", "tidy"):
                (root / f"mailcore2/{lib}").mkdir()
                (root / f"mailcore2/{lib}/a.c").write_text("int a;\n")
            dump = {"name": "mailcore2", "products": [{"name": "MailCore", "targets": ["MailCore"]}],
                    "targets": [{"name": "MailCore", "type": "regular", "path": "src",
                                 "dependencies": [{"byName": [n, None]} for n in ("ctemplate", "libetpan", "tidy")]}]
                    + [{"name": n, "type": "regular", "path": n, "dependencies": []} for n in ("ctemplate", "libetpan", "tidy")]}
            self.assertEqual(sweep.targets_behind_local_ports(dump), {"ctemplate", "libetpan", "tidy"})
            self.assertEqual(sweep.targets_behind_local_ports({"targets": dump["targets"][1:]}), set())
            folder = sweep.REPO_ROOT / sweep.LOCAL_PORTS["MailCore"]
            text = "\n".join(f.read_text() for f in folder.glob("*.swift"))
            self.assertIn("@_exported import MailCore2", text)
            self.assertIn("MailCore2", sweep.PORTS)
            # PR 1608's sweep-graph check: describe_app read the stand-in's file from OldOS's clone.
            port = {"module": "MailCore", "package_dir": "mailcore2", "port": True,
                    "files": [str(f.relative_to(sweep.REPO_ROOT)) for f in folder.glob("*.swift")]}
            self.assertTrue(all((sweep.target_base(port, None, root) / f).is_file() for f in port["files"]))

    def test_an_unpinned_branch_resolves_as_of_the_apps_commit(self):
        # Thunderbird keeps no Package.resolved and asks for swift-nio-imap's `main`, whose head
        # has since dropped the API the app calls: the branch resolves to its commit on that day.
        with tempfile.TemporaryDirectory() as tmp:
            app = Path(tmp)
            env = {"GIT_AUTHOR_DATE": "2026-11-02T10:00:00+00:00", "GIT_COMMITTER_DATE": "2026-11-02T10:00:00+00:00",
                   "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t", "GIT_COMMITTER_NAME": "t",
                   "GIT_COMMITTER_EMAIL": "t@t", "PATH": os.environ["PATH"]}
            subprocess.run(["git", "init", "-q", str(app)], check=True)
            subprocess.run(["git", "-C", str(app), "commit", "-q", "--allow-empty", "-m", "app"], check=True, env=env)
            self.assertTrue(sweep.app_commit_date(app).startswith("2026-11-02"))
        self.assertIsNone(sweep.app_commit_date(None))
        asked = []
        real_refs, real_before = sweep.remote_refs, sweep.branch_commit_before
        sweep.remote_refs = lambda repo: {"heads": {"main": "h" * 40}, "tags": {}}
        sweep.branch_commit_before = lambda repo, branch, before: asked.append((repo, branch, before)) or "o" * 40
        try:
            self.assertEqual(sweep.resolve_requirements("apple/swift-nio-imap", [("branch", "main")],
                                                        before="2026-11-02T10:00:00+00:00"), "o" * 40)
            self.assertEqual(asked, [("apple/swift-nio-imap", "main", "2026-11-02T10:00:00+00:00")])
            self.assertEqual(sweep.resolve_requirements("apple/swift-nio-imap", [("branch", "main")]), "h" * 40)
            sweep.branch_commit_before = lambda repo, branch, before: None  # history unreadable: the head
            self.assertEqual(sweep.resolve_requirements("apple/swift-nio-imap", [("branch", "main")],
                                                        before="2026-11-02T10:00:00+00:00"), "h" * 40)
        finally:
            sweep.remote_refs, sweep.branch_commit_before = real_refs, real_before

    def test_a_package_builds_with_the_traits_its_dependents_ask(self):
        # Scan 53098231006: Thunderbird's IMAP asks swift-nio-imap for a trait its default set
        # leaves off, and NIOIMAPCore built without NIOCore, so IMAP's ByteBuffers met [UInt8].
        imap = {"traits": [{"name": "default", "enabledTraits": []}, {"name": "NIO", "enabledTraits": ["Extra"]},
                           {"name": "Extra", "enabledTraits": []}]}
        asker = {"dependencies": [{"sourceControl": [{"identity": "swift-nio-imap", "traits": [{"name": "NIO"}]}]},
                                  {"sourceControl": [{"identity": "swift-nio"}]}]}
        asked = sweep.requested_traits([(asker, set())])
        self.assertEqual(asked, {"swift-nio-imap": {"NIO"}, "swift-nio": {"default"}})
        self.assertEqual(sweep.enabled_traits(imap, asked["swift-nio-imap"]), {"NIO", "Extra"})
        defaults = {"traits": [{"name": "default", "enabledTraits": ["A"]}, {"name": "A"}, {"name": "B"}]}
        self.assertEqual(sweep.enabled_traits(defaults, {"default"}), {"A"})
        self.assertEqual(sweep.enabled_traits(defaults, {"default", "B"}), {"A", "B"})
        self.assertEqual(sweep.enabled_traits(defaults, None), {"A"})
        conditional = {"dependencies": [{"sourceControl": [{"identity": "x", "traits": [
            {"name": "B", "condition": {"traits": ["Mine"]}}]}]}]}
        self.assertEqual(sweep.requested_traits([(conditional, set())]), {"x": set()})
        self.assertEqual(sweep.requested_traits([(conditional, {"Mine"})]), {"x": {"B"}})

    def test_each_source_port_folder_exists(self):
        for module, folder in sweep.SOURCE_PORTS.items():
            self.assertTrue(any((sweep.REPO_ROOT / folder).glob("*.swift")), module)

    def test_each_source_addition_is_for_wasi_alone(self):
        for module, folder in sweep.SOURCE_ADDITIONS.items():
            files = list((sweep.REPO_ROOT / folder).glob("*.swift"))
            self.assertTrue(files, module)
            for f in files:
                self.assertIn("#if os(WASI)", f.read_text(), f.name)

class SourceEdits(unittest.TestCase):
    def test_an_edit_replaces_its_text_once_and_a_moved_one_is_left_with_a_note(self):
        with tempfile.TemporaryDirectory() as folder:
            dest = Path(folder)
            (dest / "A").mkdir()
            (dest / "A" / "W.swift").write_text("@propertyWrapper\nstruct W {\n  var value = 1\n}\n")
            entry = {"source_edits": [
                {"path": "A/W.swift", "old": "struct W {\n", "new": "struct W { var wrappedValue: Int { value }\n", "why": "2019 rules"},
                {"path": "A/W.swift", "old": "gone", "new": "x", "why": "moved"},
                {"path": "A/Missing.swift", "old": "a", "new": "b", "why": "no file"}]}
            notes = sweep.apply_source_edits(entry, dest)
            self.assertIn("struct W { var wrappedValue: Int { value }\n  var value", (dest / "A" / "W.swift").read_text())
            self.assertEqual(notes[0], "A/W.swift edited in our copy: 2019 rules")
            self.assertTrue(notes[1].startswith("source edit to A/W.swift not made"))
            self.assertTrue(notes[2].startswith("source edit to A/Missing.swift not made"))

    def test_a_pin_override_is_a_release_or_a_commit(self):
        sha = "83e619c73f4be04d29b920f66570263b760e7bcb"
        self.assertEqual(sweep.override_requirement("1.26.2"), ("exact", "1.26.2"))
        self.assertEqual(sweep.override_requirement(sha), ("revision", sha))
        self.assertEqual(sweep.resolve_requirement("x/y", sweep.override_requirement(sha)), sha)

    def test_the_corpus_edits_name_their_reason(self):
        corpus = json.loads((Path(__file__).parent / "corpus.json").read_text())["apps"]
        for app in corpus:
            for edit in app.get("source_edits") or []:
                self.assertTrue(app.get("ref"), f"{app['name']}: an edited app is pinned, so its text stays put")
                self.assertTrue(edit["why"] and edit["old"] != edit["new"], app["name"])


class EmptyPackagesClaimNothing(unittest.TestCase):
    def test_a_manifest_without_targets_leaves_its_folder_to_the_app(self):
        packages = [
            {"dir": "CriticalMapsKit", "dump": {"targets": [{"name": "AppFeature"}]}},
            {"dir": "iOS", "dump": {"name": "client", "products": [], "targets": []}},
            {"dir": "Unread", "dump": None},
        ]
        self.assertEqual(sweep.claimed_package_dirs(packages), [Path("CriticalMapsKit"), Path("Unread")])


class AppHoldingLibrary(unittest.TestCase):
    def test_the_library_holding_the_xcode_apps_main_is_the_app(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "CountriesSwiftUI/Core").mkdir(parents=True)
            (root / "CountriesSwiftUI/Core/App.swift").write_text("import SwiftUI\n@main\nstruct MainApp: App {}\n")
            (root / "CountriesSwiftUI/Core/Model.swift").write_text("struct Country {}\n")
            lib = {"module": "CountriesSwiftUI", "files": ["CountriesSwiftUI/Core/App.swift", "CountriesSwiftUI/Core/Model.swift"],
                   "executable": False, "deps": []}
            members = {"CountriesSwiftUI/Core/App.swift", "CountriesSwiftUI/Core/Model.swift"}
            self.assertIs(sweep.app_holding_library(root, [lib], members), lib)
            # Another local target depending on it keeps it a library.
            other = {"module": "Widgets", "files": [], "executable": False, "deps": ["CountriesSwiftUI"]}
            self.assertIsNone(sweep.app_holding_library(root, [lib, other], members))
            # No @main among the app's files: not an app.
            (root / "CountriesSwiftUI/Core/App.swift").write_text("struct NotMain {}\n")
            self.assertIsNone(sweep.app_holding_library(root, [lib], members))


class CxxExceptionStubs(unittest.TestCase):
    def test_a_throwing_cxx_target_gets_the_weak_stubs(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "src").mkdir()
            (root / "src/parser.c").write_text("int parse(void) { return 0; }\n")
            self.assertFalse(sweep.throws_cxx_exceptions(root))
            (root / "src/scanner.cc").write_text('void scan() { throw std::runtime_error("bad"); }\n')
            self.assertTrue(sweep.throws_cxx_exceptions(root))
        self.assertIn("__attribute__((weak, noreturn)) void __cxa_throw", sweep.CXX_EXCEPTION_STUBS)
        self.assertIn("STUB ONLY", sweep.CXX_EXCEPTION_STUBS)


class UnbuiltProjectFiles(unittest.TestCase):
    def test_files_the_project_compiles_and_no_module_builds_are_named(self):
        members = {"iOS/App.swift", "iOS/AppConfiguration.swift", "Shared/Model.swift", "Legacy/Old.swift", "Demo/DemoApp.swift"}
        targets = [{"module": "App", "files": ["Shared/Model.swift"]},
                   {"module": "Skipped", "files": ["iOS/AppConfiguration.swift"], "skip": True}]
        notes = ["left out a second @main: Demo/DemoApp.swift"]
        self.assertEqual(sweep.unbuilt_project_files(members, targets, ["Legacy"], notes),
                         ["iOS/App.swift", "iOS/AppConfiguration.swift"])

    def test_a_local_packages_own_files_are_not_the_app_targets(self):
        # Mlem's synced Packages folder holds MlemMiddleware, whose test target no app compiles.
        members = {"Mlem/App.swift", "Mlem/Packages/MlemMiddleware/Tests/MlemMiddlewareTests/MlemMiddlewareTests.swift"}
        targets = [{"module": "Mlem", "files": []}]
        self.assertEqual(sweep.unbuilt_project_files(members, targets, [], [], [Path("Mlem/Packages/MlemMiddleware")]),
                         ["Mlem/App.swift"])
        # A root package: its Sources and Tests are its own, the app's folders stay the app's.
        self.assertEqual(sweep.unbuilt_project_files({"App/Main.swift", "Tests/T/T.swift"}, [], [], [], [Path(".")]),
                         ["App/Main.swift"])

    def test_the_report_counts_an_app_with_unbuilt_files_as_not_clean(self):
        with tempfile.TemporaryDirectory() as folder:
            f = Path(folder, "shard0.json")
            f.write_text(json.dumps({"batch": 0, "deps": "ok", "ios": True, "apps": [
                {"name": "CriticalMaps", "repo": "o/r", "sha": "0" * 40, "targets": [{"module": "A", "status": "ok", "errors": []}],
                 "unbuilt_files": ["iOS/App.swift", "iOS/AppConfiguration.swift"]}]}))
            md, js = Path(folder, "r.md"), Path(folder, "r.json")
            subprocess.run([sys.executable, "-I", str(HERE / "report.py"), "--sweep", str(f), "--md", str(md), "--json", str(js)],
                           check=True, capture_output=True)
            text, data = md.read_text(), json.loads(js.read_text())
        self.assertIn("2 project files not built", text)
        self.assertIn("iOS/App.swift", text)
        self.assertEqual(data["unbuilt_files"], {"CriticalMaps": ["iOS/App.swift", "iOS/AppConfiguration.swift"]})


class AppleDefaultTraits(unittest.TestCase):
    def test_sqlite_swift_takes_the_system_sqlite_as_on_ios(self):
        # Its manifest, read on Linux, defaults to the embedded SQLite (SQLiteSwiftCSQLite).
        dump = {"name": "SQLite.swift", "traits": [
            {"name": "SystemSQLite", "enabledTraits": []}, {"name": "SQLiteSwiftCSQLite", "enabledTraits": []},
            {"name": "default", "enabledTraits": ["SQLiteSwiftCSQLite"]}]}
        self.assertEqual(sweep.default_traits(dump), {"SystemSQLite"})
        other = dict(dump, name="Other")
        self.assertEqual(sweep.default_traits(other), {"SQLiteSwiftCSQLite"})


class DecimalTraitFromPow(unittest.TestCase):
    def test_a_decimal_made_by_pow_with_an_integer_exponent_needs_the_trait(self):
        # SocketIO's backoff: Foundation's only integer-exponent pow is Decimal's, bridged `as NSNumber`.
        self.assertIn("DecimalFormatting", sweep.app_traits.needed_in_text("let backoffFactor = pow(1.5, attempts)"))
        self.assertNotIn("DecimalFormatting", sweep.app_traits.needed_in_text("let area = pow(radius, 2)"))


if __name__ == "__main__":
    unittest.main()
