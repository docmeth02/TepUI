#!/usr/bin/env python3
"""What apps can see of TepUI that Apple's frameworks don't have. Every such name is a promise, so own-names.txt lists them.

    swift build && Tools/ownnames.py            # fails if a name is new or gone
    swift build && Tools/ownnames.py --update   # writes the list

Names of what apps shouldn't use are `package`, or start with an underscore where a public signature needs them.
`? name` in the list is one that only newer SDKs of Apple's have, so it counts as ours or not by the Xcode that is used.
Runs on a Mac, which has Apple's names. What is compiled only elsewhere, as much of TepCharts, isn't looked at.
"""
import glob, json, os, re, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIST = os.path.join(ROOT, "Tools/own-names.txt")
MODULES = """TepAdaptive TepAndroid TepAppKit TepAVKit TepCharts TepCombine TepCore TepCoreGraphics TepCoreLocation TepGTK TepMapKit
TepOSLog TepPhotosUI TepSwiftData TepTipKit TepUI TepUIKit TepWebKit TepWinUI""".split()


def run(*command):
    return subprocess.run(command, cwd=ROOT, check=True, capture_output=True, text=True).stdout.strip()


def apples_words():
    """Every word of the interfaces and headers in the SDKs for the Mac and the iPhone."""
    words = set()
    for name in "macosx", "iphoneos":
        sdk = run("xcrun", "--sdk", name, "--show-sdk-path")
        files = glob.glob(f"{sdk}/System/Library/Frameworks/*.framework/**/*.swiftinterface", recursive=True)
        files += glob.glob(f"{sdk}/System/Library/Frameworks/*.framework/Headers/*.h")
        files += glob.glob(f"{sdk}/usr/lib/swift/*.swiftmodule/*.swiftinterface")
        for file in files:
            if file.endswith(".h") or "arm64" in file:
                words.update(re.findall(r"[A-Za-z_]\w*", open(file, errors="ignore").read()))
    return words


def own_names():
    products = run("swift", "build", "--show-bin-path")
    words, names = apples_words(), set()
    with tempfile.TemporaryDirectory() as folder:
        for module in MODULES:
            run("xcrun", "swift-symbolgraph-extract", "-module-name", module, "-I", products, "-I", f"{products}/Modules",
                "-target", "arm64-apple-macos14.0", "-sdk", run("xcrun", "--show-sdk-path"), "-output-dir", folder,
                "-minimum-access-level", "public", "-Xcc", f"-fmodule-map-file={ROOT}/Sources/CTepRuntimeShims/include/module.modulemap")
        for file in glob.glob(f"{folder}/*.json"):
            module = re.split(r"[@.]", os.path.basename(file))[0]
            for symbol in json.load(open(file))["symbols"]:
                path = [part.split("(")[0] for part in symbol["pathComponents"]]
                # A view has every modifier of `View` again. Then: operators, names that say they aren't for apps, members of a listed type.
                if "::SYNTHESIZED::" in symbol["identifier"]["precise"] or "location" not in symbol or not path[-1][:1].isalpha() or any(part.startswith("_") for part in path):
                    continue
                # Swift shows these with other names than their headers have.
                if re.match(r"(UI|CG|CL|MK)[A-Z]", path[0]) and path[0] in words:
                    continue
                if path[-1] not in words and all(part in words for part in path[:-1]):
                    names.add(f"{module} {'.'.join(path)}")
    return sorted(names)


def main():
    names = own_names()
    lines = open(LIST).read().splitlines()
    newer = [line[2:] for line in lines if line.startswith("? ")]
    names = [name for name in names if name not in newer]
    if "--update" in sys.argv:
        open(LIST, "w").write("".join(name + "\n" for name in names + ["? " + name for name in newer]))
        return print(f"{len(names)} names")
    listed = [line for line in lines if not line.startswith("? ")]
    new, gone = sorted(set(names) - set(listed)), sorted(set(listed) - set(names))
    for name in new:
        print(f"new: {name}")
    for name in gone:
        print(f"gone: {name}")
    if new or gone:
        sys.exit("Apps see these names. Make new ones `package` if apps don't need them; else run Tools/ownnames.py --update.")
    print(f"{len(names)} names of TepUI's own, all listed")


main()
