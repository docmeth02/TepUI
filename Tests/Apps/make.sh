#!/bin/bash
# Makes a new app with `tepui init` and gives it the source of one of the apps here: make.sh <Fieldbook|Errands|Budget|Letters> <folder>
# The folder can be the one of another app, whose build it then goes on with. Letters has scenes of its own, so it is the last.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
FROM="$ROOT/Tests/Apps/$1"
[ -d "$FROM" ] || FROM="$ROOT/Examples/$1"
if [ ! -d "$2" ]; then
    swift build --package-path "$ROOT" --product tepui
    "$(swift build --package-path "$ROOT" --show-bin-path)/tepui" init "Small App" --dir "$2" --bundle-id org.example.small --tepui-path "$ROOT"
fi
cp "$FROM"/*.swift "$2/Sources/SmallAppUI/"
