#!/bin/bash
# The NDK that Gradle wants. Gradle itself downloads it once, and a download that breaks off fails the build.
for attempt in 1 2 3 4; do
  yes | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" "ndk;28.2.13676358" > /tmp/ndk.log 2>&1
  [ -f "$ANDROID_HOME/ndk/28.2.13676358/source.properties" ] && exit 0
  echo "::warning::The NDK's download failed (attempt $attempt)"; tail -5 /tmp/ndk.log
  sleep $((attempt * 15))
done
exit 1
