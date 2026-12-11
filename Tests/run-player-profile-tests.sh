#!/bin/sh
set -eu
repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
build_dir=$(mktemp -d "${TMPDIR:-/tmp}/squarepuzzle-profile-tests.XXXXXX")
trap 'rm -rf "$build_dir"' EXIT
xcrun swiftc -module-cache-path "$build_dir/modules" \
  "$repo_dir/SquarePuzzle/Game/PlayerProfile.swift" \
  "$repo_dir/Tests/PlayerProfileTests.swift" \
  -o "$build_dir/profile-tests"
"$build_dir/profile-tests"
