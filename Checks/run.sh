#!/bin/sh
# Run with sh Checks/run.sh. No downloads, services, Xcode or changes outside this repository.
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
export TMPDIR="$PWD/.build"
export PYTHONDONTWRITEBYTECODE=1
date -u '+UTC %Y-%m-%d %H:%M:%S'
uname -sm
if [ -e .git ] && command -v git >/dev/null; then
    git rev-parse HEAD
    git status --short --branch
else
    echo 'Source archive, no local commit information'
fi
cc --version | head -n 1
python3 --version
for tool in swift swiftc xcodebuild xcrun; do
    command -v "$tool" || echo "$tool absent"
done
echo '== C production geometry =='
cc -std=c11 -Wall -Wextra -Werror -pedantic App/Geometry/Geometry.c Checks/geometry.c -lm -o .build/geometry
.build/geometry
echo '== SQLite production schema and statements =='
python3 Checks/storage.py
echo '== Project structure only =='
python3 Checks/project.py
echo '== Portable checks complete. No Swift, iOS or signing verification. =='
