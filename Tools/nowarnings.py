#!/usr/bin/env python3
"""Runs a build and fails if a compiler warned of anything in our sources: nowarnings.py swift build

On GitHub it only keeps the warnings, so that the tests still run; `nowarnings.py --check` at the end of a job fails.

Warnings of toolchains and of SwiftPM itself, which name no line of a source file, don't count.
"""
import os
import re
import shutil
import subprocess
import sys

COLORS = re.compile(r"\x1b\[[0-9;]*m|\x1b\]8;;.*?(?:\x1b\\|\x07)")
WARNINGS = [
    re.compile(r"^(?!\s).*\.(?:swift|c|h|m|mm|cpp):\d+:\d+: warning: "),  # Swift and C
    re.compile(r"^macro expansion .*: warning: "),
    re.compile(r"^\s*\S.*\(\d+,\d+\): warning \w+: "),  # C# and XAML
    re.compile(r"^w: "),  # Kotlin
]
NOT_OURS = re.compile(r"[/\\](?:checkouts|SDKs|Toolchains|usr[/\\]lib)[/\\]|\.swiftmodule[/\\]")


KEPT = os.path.join(os.environ["RUNNER_TEMP"], "compiler-warnings.txt") if "RUNNER_TEMP" in os.environ else None


def warning(line):
    line = COLORS.sub("", line).rstrip()
    if any(pattern.search(line) for pattern in WARNINGS) and not NOT_OURS.search(line.split(" warning")[0]):
        return line.strip()
    return None


def main(command):
    # On Windows, `gradle` and others are scripts, which only their whole path starts.
    program = shutil.which(command[0]) or command[0]
    build = subprocess.Popen([program, *command[1:]], stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    found = {}
    for raw in build.stdout:
        sys.stdout.buffer.write(raw)
        sys.stdout.buffer.flush()
        if text := warning(raw.decode("utf-8", "replace")):
            found[text] = None
    status = build.wait()
    if status:
        return 128 - status if status < 0 else status
    if KEPT:
        with open(KEPT, "a", encoding="utf-8") as file:
            file.writelines(text + "\n" for text in found)
        return 0
    return tell(found)


def tell(found):
    if found:
        print(f"\n{len(found)} compiler warning(s). TepUI builds without any:")
        for text in found:
            print("  " + text.encode("ascii", "replace").decode())
    return 1 if found else 0


def check():
    if not KEPT or not os.path.exists(KEPT):
        print("No build of this job ran with nowarnings.py")
        return 1
    with open(KEPT, encoding="utf-8") as file:
        return tell(dict.fromkeys(file.read().splitlines()))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    sys.exit(check() if sys.argv[1] == "--check" else main(sys.argv[1:]))
