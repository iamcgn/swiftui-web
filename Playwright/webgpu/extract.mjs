// The shipped painters' scripts, unchanged, out of their Swift files.
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
const dir = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'Packages', 'WebGraphics', 'Sources', 'WebGraphicsCanvas');
const script = name => readFileSync(join(dir, name + '.swift'), 'utf8').match(/static let source = #"""\n([\s\S]*?)\n\s*"""#/)[1];
export const painter2d = script('PainterScript'), painterGL = script('PainterGLScript');
