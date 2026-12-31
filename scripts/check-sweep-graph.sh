#!/usr/bin/env bash
# Whether the coverage sweep's packages still load: for every batch of the corpus, the sweep
# package that `sweep.py prepare` writes has to resolve, with no package or target declared twice.
# PR 1540 passed every other check and failed all eight shards of the next scan this way: a remote
# dependency in SwiftUIWeb's manifest (swift-nio) sat beside the copy the sweep builds from an
# app's sources. Run by CI's sweep-graph job when a pull request changes a manifest or the sweep;
# it only resolves and describes the packages, it builds nothing.
set -euo pipefail
base="${1:-}"
if [ -n "$base" ] && ! git diff --name-only "$base"...HEAD | grep -qE '(^|/)Package\.swift$|^Tools/Coverage/|^Packages/'; then
  echo "No manifest, package or sweep change since $base: nothing to check."
  exit 0
fi
work=/tmp/sweep-graph
rm -rf "$work"; mkdir -p "$work"
python3 Tools/Coverage/sweep.py plan --corpus Tools/Coverage/corpus.json --work "$work/corpus" -o "$work/plan.json"
batches=$(python3 -c 'import json,sys; print(" ".join(str(i) for i in range(len(json.load(open(sys.argv[1]))["batches"]))))' "$work/plan.json")
failed=""
for b in $batches; do
  echo "::group::batch $b"
  python3 Tools/Coverage/sweep.py fetch --plan "$work/plan.json" --work "$work/corpus" --batch "$b"
  python3 Tools/Coverage/sweep.py prepare --plan "$work/plan.json" --work "$work/corpus" --batch "$b" --root "$PWD" --ios -o "$work/pkg-$b"
  if scripts/swift-retry-crash.sh swift package --package-path "$work/pkg-$b" resolve \
     && swift package --package-path "$work/pkg-$b" describe --type json > /dev/null; then
    echo "batch $b: the package graph loads"
  else
    failed="$failed $b"
  fi
  echo "::endgroup::"
done
if [ -n "$failed" ]; then
  echo "::error::The sweep package of batch(es)$failed doesn't load (see the errors above): a full scan would fail there."
  exit 1
fi
echo "Every batch's sweep package loads."
