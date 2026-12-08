#!/usr/bin/env python3
"""Fixtures for the coverage tools: `python3 -I Tools/Coverage/test_coverage.py`.

surface.py infers an associated type (`Body`, `Iterator`) only for a type that conforms to a
protocol declaring it, and report.py says which branches of `#if os(iOS)` the shards built.
"""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import report  # noqa: E402
import surface  # noqa: E402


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


if __name__ == "__main__":
    unittest.main()
