#!/usr/bin/env bash
# Whether the coverage sweep's packages still load: for every batch of the corpus, the sweep
# package that `sweep.py prepare` writes has to resolve, with no package or target declared twice.
# PR 1540 passed every other check and failed all eight shards of the next scan this way: a remote
# dependency in SwiftUIWeb's manifest (swift-nio) sat beside the copy the sweep builds from an
# app's sources. Run by CI's sweep-graph job when a pull request changes a manifest or the sweep;
# it only plans, resolves and describes the packages, it builds nothing.
set -euo pipefail
base="${1:-}"
if [ -n "$base" ] && ! git diff --name-only "$base"...HEAD | grep -qE '(^|/)Package\.swift$|^Tools/Coverage/|^Packages/'; then
  echo "No manifest, package or sweep change since $base: nothing to check."
  exit 0
fi
work=/tmp/sweep-graph
rm -rf "$work"; mkdir -p "$work"
python3 Tools/Coverage/sweep.py plan --corpus Tools/Coverage/corpus.json --work "$work/corpus" -o "$work/plan.json" 2>&1 | tee "$work/plan.log"
# The plan builds an app without its packages when it can't read them (scan 52937521249 built
# Thunderbird with none, as NIOSSL's port files were looked for in the wrong folder): the graph
# then still loads, but the scan counts hundreds of errors that aren't the app's.
if grep -E "packages not usable" "$work/plan.log"; then
  echo "::error::The plan couldn't read some apps' packages (above): a full scan would build them without those packages."
  exit 1
fi
# Files an app's Xcode target compiles that the plan builds in no module: listed, not failed,
# since the full scan reports them per app (report.py's "built nowhere" table).
if grep -E "Swift files its project compiles are not built" "$work/plan.log"; then
  echo "::warning::Some apps' project files are built in no module (above)."
else
  echo "Every app's project files are built in some module."
fi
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
