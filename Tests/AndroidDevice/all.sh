#!/bin/bash
# Drives the test app and the demo of TepWebGPU on one device: all.sh <the test app's APK> <folder for screenshots> [1|2, for half of it]
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
FAILED=0
python3 "$ROOT/Tests/AndroidDevice/device_test.py" "$1" --out "$2" ${3:+--half "$3"} || FAILED=1
[ "${3:-1}" = 2 ] || python3 "$ROOT/Packages/TepWebGPU/Tests/demo_test.py" "$ROOT"/Packages/TepWebGPU/Demo/dist/*.apk --out "$2/webgpu" || FAILED=1
# The small apps of Tests/Apps, if their APKs are in $SMALL_APPS.
for APP in ${SMALL_APPS:+Fieldbook Errands Budget Letters}; do
    python3 "$ROOT/Tests/Apps/use.py" android $APP "$SMALL_APPS/$APP.apk" --out "$2/$APP" || FAILED=1
done
exit $FAILED
