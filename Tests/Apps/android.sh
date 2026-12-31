#!/bin/bash
# Makes the release APKs of the apps here: android.sh <arm64|x86_64> <folder>
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
export TEPUI_KEYSTORE_PASSWORD=test-only-password
mkdir -p "$2/apks"
for APP in ${APPS:-Fieldbook Errands Budget Letters}; do
    "$HERE/make.sh" $APP "$2/SmallApp"
    cd "$2/SmallApp"
    [ -f test.jks ] || keytool -genkeypair -keystore test.jks -storepass "$TEPUI_KEYSTORE_PASSWORD" -alias upload \
        -keyalg RSA -validity 30 -dname CN=Test
    rm -f dist/*.apk  # not the build beside it, which the next app goes on with
    "$(swift build --package-path "$HERE/../.." --show-bin-path)/tepui" package --target android --arch "$1" --keystore test.jks
    cp dist/*.apk "$2/apks/$APP.apk"
done
