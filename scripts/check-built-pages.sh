#!/usr/bin/env bash
# The landing and progress pages' data files (SupportData.swift, ProgressData.swift) are built,
# not committed (decision 0016). This checks, on a checkout where nothing generated them yet,
# that the generator writes both files, that they declare every SupportData/ProgressData member
# the page sources use (so `swift run Landing` / `swift run Progress` after the generator
# resolves its names), and that the gist export lists the generated file. Nothing is published.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
LANDING=Examples/Landing/Sources/Landing
PROGRESS=Examples/Progress/Sources/Progress
fail() { echo "::error::$*"; exit 1; }
# The full matrix too: the generator writes it, ignored, beside the short page that links it (#1413).
for f in "$LANDING/SupportData.swift" "$PROGRESS/ProgressData.swift" Docs/support-matrix.full.md; do
  git ls-files --error-unmatch "$f" >/dev/null 2>&1 && fail "$f is committed; it is built by scripts/gen-progress.py"
done
python3 scripts/gen-progress.py >/dev/null
check_refs() {  # $1 type name, $2 sources dir, $3 generated file
  local missing=0
  for member in $(grep -rhoE "\b$1\.[A-Za-z_]+" "$2" --include='*.swift' | grep -v "^$1\.swift$" | sed "s/^$1\.//" | sort -u); do
    [[ "$member" == swift ]] && continue
    grep -qE "static (let|var|func) $member\b" "$3" || { echo "::error::$3 does not declare $1.$member"; missing=1; }
  done
  return $missing
}
test -s "$LANDING/SupportData.swift" || fail "the generator did not write $LANDING/SupportData.swift"
test -s "$PROGRESS/ProgressData.swift" || fail "the generator did not write $PROGRESS/ProgressData.swift"
check_refs SupportData "$LANDING" "$LANDING/SupportData.swift"
check_refs ProgressData "$PROGRESS" "$PROGRESS/ProgressData.swift"
FILES="$(scripts/landing-gist.sh files)"
for want in LandingApp.swift SupportData.swift; do
  grep -qx "$want" <<<"$FILES" || fail "the gist export would leave out $want"
done
echo "built pages: data generated, every referenced member declared, gist export lists: $(tr '\n' ' ' <<<"$FILES")"
