#!/bin/bash
# Fetches the newest BuzzMaster.zip and window pictures into build-output/.
set -euo pipefail
cd "$(dirname "$0")/.."
git fetch -q --depth 1 origin +build-output:refs/remotes/origin/build-output
rm -rf build-output && mkdir build-output
git archive origin/build-output | tar -x -C build-output
cat build-output/README.md
echo "You are on   $(git rev-parse HEAD)"
ls build-output build-output/pictures
