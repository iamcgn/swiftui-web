#!/bin/bash
# Puts results/ on the results branch under a folder named for the job. $URL is the repository.
part=$1 b=claude/metal-webgpu-results
[ "$RUNNER_ENVIRONMENT" = self-hosted ] || git config --global --add safe.directory '*'   # never a person's own settings
for try in $(seq 1 12); do
  rm -rf out; git -c credential.helper= clone -q --depth 1 -b $b "$URL" out 2>/dev/null || { mkdir out; git -C out init -q -b $b; git -C out remote add origin "$URL"; }
  rm -rf "out/$part"; mkdir -p "out/$part"; cp -R results/. "out/$part/"; echo "$GITHUB_SHA" > "out/$part/SHA"
  git -C out add -A
  git -C out -c user.name=webgpu-metal -c user.email=actions@users.noreply.github.com commit -q -m "Results of ${GITHUB_SHA::8}: $part" || exit 0
  git -C out -c credential.helper= push -q origin HEAD:$b && exit 0
  sleep $((RANDOM % 6 + 2))
done
exit 1
