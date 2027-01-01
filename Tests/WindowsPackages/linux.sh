#!/bin/bash
# Makes the installer of a new app for Windows on Linux, of the parts that test.ps1 has built on Windows.
# Needs Swift, NSIS and unzip. test.ps1 then installs it on Windows.
#
#   Tests/WindowsPackages/linux.sh <folder "parts" of test.ps1> <empty folder>
set -euo pipefail
parts=$(cd "$1" && pwd)
mkdir -p "$2"
work=$(cd "$2" && pwd)
cd "$(dirname "$0")/../.."
swift build --product tepui
tepui=$(swift build --show-bin-path)/tepui
"$tepui" init "Packaged App" --dir "$work/app" --tepui-path "$PWD"
cd "$work/app"
# An icon of 32 x 32 red pixels, as a catalog has it.
mkdir -p Assets.xcassets/AppIcon.appiconset
python3 - Assets.xcassets/AppIcon.appiconset/icon_32.png <<'END'
import struct, sys, zlib
def chunk(kind, data): return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
rows = (b"\0" + b"\xff\0\0\xff" * 32) * 32
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 32, 32, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
END
"$tepui" package --target windows --arch x86_64 --format nsis --product PackagedAppBridge --swift-dll "$parts/library/PackagedAppBridge.dll" \
    --host-pack "$parts/host.zip" --app-name "Packaged App" --version 1.2.3 --url-scheme packagedapp --opens text/plain,.packaged --out "$work/dist"
ls -l "$work"/dist/*-Setup.exe
