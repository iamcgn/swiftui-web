#!/usr/bin/env python3
"""Writes Runtime/*.js into Sources/WebGPUMetal/Scripts.swift, less their comments and
indentation: a Swift package for wasm has no resources to load them from. --check only compares."""
import re, sys, pathlib
here = pathlib.Path(__file__).parent
def small(text):
    lines = [re.sub(r'\s+//[^\'"`]*$', '', l).strip() for l in text.split('\n')]
    return '\n'.join(l for l in lines if l and not l.startswith('//'))
out = ['// Written by embed.py from Runtime/*.js.', '#if os(WASI)', 'enum _MetalScripts {']
for name in ['metal', 'view']:
    out += [f'    static let {name} = #"""', small((here / f'Runtime/{name}.js').read_text()), '"""#']
text = '\n'.join(out + ['}', '#endif', ''])
target = here / 'Sources/WebGPUMetal/Scripts.swift'
if '--check' in sys.argv: sys.exit(0 if target.exists() and target.read_text() == text else 'Scripts.swift is out of date: run embed.py')
target.write_text(text)
