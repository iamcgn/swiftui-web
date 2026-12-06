#!/bin/bash
# Signs this job's later git requests to github.com with the job's own token (GH_TOKEN).
#
# GitHub at times refuses anonymous clones from its hosted runners ("could not read Username for
# 'https://github.com'"), which failed SwiftPM's dependency fetches and the sweep's app clones on
# pull requests whose code had nothing to do with it. A signed request is not refused that way.
#
# The header goes in through GIT_CONFIG_* in GITHUB_ENV, so it reaches every later step's git
# (SwiftPM's included) without being written to any repository's config, the self-hosted Mac's
# clones included. Use it after an actions/checkout with `persist-credentials: false`: a checkout
# that keeps its own header in .git/config would then send two, which GitHub turns away.
set -euo pipefail
if [ -z "${GH_TOKEN:-}" ]; then
  echo "No token; git requests stay anonymous."
  exit 0
fi
basic=$(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')
echo "::add-mask::$basic"
{
  echo "GIT_CONFIG_COUNT=1"
  echo "GIT_CONFIG_KEY_0=http.https://github.com/.extraheader"
  echo "GIT_CONFIG_VALUE_0=AUTHORIZATION: basic $basic"
} >> "$GITHUB_ENV"
echo "git requests to github.com are signed with the job's token."
