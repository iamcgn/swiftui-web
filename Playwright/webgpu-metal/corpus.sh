#!/bin/bash
# The .metal files (and headers) of the apps the sweep covers (Tools/Coverage/corpus.json), into $1.
mkdir -p "$1"; cd "$1"
python3 -I - "$GITHUB_WORKSPACE/Tools/Coverage/corpus.json" <<'P' > list
import json, sys
d = json.load(open(sys.argv[1])); d = d if isinstance(d, list) else next(v for v in d.values() if isinstance(v, list))
for a in d: print(a["repo"], a.get("commit") or a.get("sha") or "")
P
while read -r repo _ <&3; do
  dir=${repo/\//__}
  git clone -q --depth 1 --filter=blob:none --no-checkout "https://github.com/$repo" "$dir" < /dev/null 2>/dev/null || { echo "no $repo"; continue; }
  if git -C "$dir" ls-tree -r --name-only HEAD | grep '\.metal"*$' > /dev/null; then
    git -C "$dir" sparse-checkout set --no-cone '*.metal' '*.h' && git -C "$dir" checkout -q; echo "$repo: $(find "$dir" -name '*.metal' | wc -l) shader files"
  else echo "$repo: none"; rm -rf "$dir"; fi
done 3< list
# Read by .github/workflows/webgpu-metal-compiler.yml; nothing it fetches is kept.
