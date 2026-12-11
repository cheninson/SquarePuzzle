#!/bin/sh
set -eu
repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
build_dir=$(mktemp -d "${TMPDIR:-/tmp}/squarepuzzle-ad-tests.XXXXXX")
trap 'rm -rf "$build_dir"' EXIT
xcrun swiftc -module-cache-path "$build_dir/modules" \
  "$repo_dir/SquarePuzzle/Services/InterstitialCadence.swift" \
  "$repo_dir/SquarePuzzle/Services/RewardedAdSession.swift" \
  "$repo_dir/Tests/InterstitialCadenceTests.swift" \
  -o "$build_dir/ad-tests"
"$build_dir/ad-tests"
