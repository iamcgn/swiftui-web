#!/usr/bin/env bash
# Runs a SwiftPM setup command (swift sdk install, swift package resolve) and runs it again, at
# most twice more, only when it dies on signal 11 (exit 139), or on signal 6 (134) with the same
# cause named. On Linux, SwiftPM at times crashes in URLSession's teardown after a download has
# finished (issue 721; Swift 6.4.4 aborts there: "_MultiHandle deallocated"); that is the setup's own
# crash, not the code under test, so the build and test steps themselves are never run through
# this. Any other failure, and a third crash, fails the step as before.
#
# A crash can come after `swift sdk install` has finished installing the bundle; the next try
# then reports the SDK as already installed, which counts as done.
set -uo pipefail
[ $# -gt 0 ] || { echo "usage: $0 command [arguments...]" >&2; exit 2; }
log="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/swift-retry-crash.$$.log"
for attempt in 1 2 3; do
  "$@" 2>&1 | tee "$log"
  status=${PIPESTATUS[0]}
  [ "$status" -eq 0 ] && exit 0
  if [ "$attempt" -gt 1 ] && [ "${1:-}" = swift ] && [ "${2:-}" = sdk ] && [ "${3:-}" = install ] \
     && grep -qi 'already installed' "$log"; then
    echo "The SDK was installed before the crash; continuing."
    exit 0
  fi
  if [ "$status" -eq 134 ] && ! grep -q '_MultiHandle deallocated' "$log"; then exit "$status"; fi
  if { [ "$status" -ne 139 ] && [ "$status" -ne 134 ]; } || [ "$attempt" -eq 3 ]; then exit "$status"; fi
  echo "::warning::'$*' crashed with signal $((status - 128)) (SwiftPM's URLSession teardown, issue 721); trying again ($((attempt + 1)) of 3)."
  sleep 5
done
