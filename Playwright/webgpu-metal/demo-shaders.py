#!/usr/bin/env python3
"""The demo's shaders (the `static let source` strings of Renderers.swift) as .metal files."""
import re, sys, pathlib
text = (pathlib.Path(__file__).parents[2] / 'Examples/MetalDemo/Sources/MetalDemo/Renderers.swift').read_text()
out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
for name, source in re.findall(r'final class (\w+): Renderer \{.*?static let source = """\n(.*?)\n    """', text, re.S): (out / f'demo-{name}.metal').write_text(source)
