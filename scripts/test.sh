#!/bin/bash
# Runs the tests with Xcode, or with only the Command Line Tools, where `swift test`
# does not find the Testing framework by itself.
set -euo pipefail
cd "$(dirname "$0")/.."

developer=$(xcode-select -p)
frameworks="$developer/Library/Developer/Frameworks"
flags=()
if [[ "$developer" == *CommandLineTools* && -d "$frameworks/Testing.framework" ]]; then
  flags=(
    -Xswiftc -F -Xswiftc "$frameworks"
    -Xlinker -F -Xlinker "$frameworks"
    -Xlinker -rpath -Xlinker "$frameworks"
    -Xlinker -rpath -Xlinker "$developer/Library/Developer/usr/lib"
  )
fi
exec swift test --scratch-path .build/tests ${flags[@]+"${flags[@]}"} "$@"
