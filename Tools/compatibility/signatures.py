#!/usr/bin/env python3
"""Which signatures of Apple's SwiftUI and Charts TepUI lacks. The scorecard compares names; this compares argument labels.

    swift build && Tools/compatibility/signatures.py [--charts <folder>]

Runs on a Mac. TepCharts' own part is compiled only elsewhere: --charts names a folder with its symbol graph, made on Linux with
`swift-symbolgraph-extract -module-name TepCharts`. Prints every signature that is neither there nor in signatures.txt, which says
what is left out and why: a pattern of names, a bar, and the reason.
"""
import collections, fnmatch, glob, json, os, re, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LEFT_OUT = os.path.join(ROOT, "Tools/compatibility/signatures.txt")


def run(*command):
    return subprocess.run(command, cwd=ROOT, check=True, capture_output=True, text=True).stdout.strip()


# What a type gets from these is compared as "Type: Protocol", not member by member.
PROTOCOLS = {"Hashable", "Equatable", "Comparable", "Encodable", "Decodable", "CaseIterable", "Identifiable", "Sendable", "Animatable",
             "OptionSet", "RawRepresentable", "ExpressibleByStringLiteral", "RandomAccessCollection", "Shape", "InsettableShape",
             "Layout", "Scene", "Commands", "ToolbarContent", "TabContent", "TableRowContent", "Transferable"}
OF_PROTOCOLS = {"hashValue", "hash(into:)", "encode(to:)", "init(from:)", "allCases", "customMirror", "debugDescription", "description",
                "animatableData", "AnimatableData", "body", "body(content:)", "body(content:phase:)", "makeBody(configuration:)"}


def symbols(files):
    """Every public symbol: its path with labels, and its declarations. Inherited, deprecated and underscored ones aren't in it."""
    found = collections.defaultdict(set)
    for file in files:
        graph = json.load(open(file))
        types = {symbol["identifier"]["precise"]: ".".join(symbol["pathComponents"]) for symbol in graph["symbols"]
                 if symbol["kind"]["identifier"] in ("swift.struct", "swift.enum", "swift.class")
                 and not any(part.startswith("_") for part in symbol["pathComponents"])}
        for one in graph["relationships"]:
            protocol = one.get("targetFallback", one["target"]).split(".")[-1]
            if one["kind"] == "conformsTo" and one["source"] in types and protocol in PROTOCOLS:
                found[f"{types[one['source']]}: {protocol}"].add("conformance")
        for symbol in graph["symbols"]:
            path = symbol["pathComponents"]
            deprecated = any("deprecated" in one or one.get("isUnconditionallyDeprecated") for one in symbol.get("availability", []))
            if "::SYNTHESIZED::" in symbol["identifier"]["precise"] or deprecated or any(part.startswith("_") for part in path):
                continue
            if path[-1] in OF_PROTOCOLS or OF_PROTOCOLS & set(path[:-1]):
                continue
            kind = symbol["kind"]["identifier"].removeprefix("swift.")
            if kind not in ("typealias", "associatedtype", "func.op"):
                found[".".join(path)].add("".join(part["spelling"] for part in symbol.get("declarationFragments", [])))
    return found


def extract(folder, module, *options):
    run("xcrun", "swift-symbolgraph-extract", "-module-name", module, "-output-dir", folder, "-minimum-access-level", "public", *options)
    files = glob.glob(f"{folder}/*.json")
    found = symbols(files)
    for file in files:
        os.remove(file)
    return found


def parameters(declaration):
    """The labels of a function, and which of them can be left out."""
    text = re.sub(r"@\w+(<[^()]*>|\([^()]*\))?\s*(?=[\w@])", "", " ".join(declaration.split()))
    start = re.search(r"(func\s+[^\s(<]+|\binit[?!]?|\bsubscript)\s*", text)
    if not start:
        return None
    depth, current, found, inside = 0, "", [], False
    for index in range(start.end(), len(text)):
        char = text[index]
        if char in "([{<":
            depth += 1
            if depth == 1 and char == "(":
                inside = True
                continue
        elif char in ")]}" or char == ">" and text[index - 1] != "-":
            depth -= 1
            if depth == 0 and inside:
                break
        if inside and char == "," and depth == 1:
            found.append(current)
            current = ""
        elif inside:
            current += char
    if current.strip():
        found.append(current)
    return [(one.split(":")[0].split()[0], " = " in one or "..." in one) for one in found]


def covers(own, wanted):
    """Whether a call with the labels `wanted` finds `own`, which may have more that have a default."""
    index = 0
    for label, has_default in own:
        if index < len(wanted) and wanted[index] == label:
            index += 1
        elif not has_default:
            return False
    return index == len(wanted)


def main():
    sdk = run("xcrun", "--show-sdk-path")
    products = run("swift", "build", "--show-bin-path")
    apples, own = collections.defaultdict(set), collections.defaultdict(set)
    charts = sys.argv[sys.argv.index("--charts") + 1] if "--charts" in sys.argv else None
    with tempfile.TemporaryDirectory() as folder:
        for name, target in ("iphoneos", "arm64-apple-ios27.0"), ("macosx", "arm64-apple-macos27.0"):
            path = run("xcrun", "--sdk", name, "--show-sdk-path")
            for module in ["SwiftUI", "SwiftUICore"] + (["Charts"] if charts else []):
                for key, declarations in extract(folder, module, "-target", target, "-sdk", path).items():
                    apples[key] |= declarations
        for module in "TepCore", "TepUI":
            graph = extract(folder, module, "-target", "arm64-apple-macos14.0", "-sdk", sdk, "-I", products,
                            "-Xcc", f"-fmodule-map-file={ROOT}/Sources/CTepRuntimeShims/include/module.modulemap")
            for key, declarations in graph.items():
                own[key] |= declarations
    if charts:
        for key, declarations in symbols(glob.glob(f"{charts}/*.json")).items():
            own[key] |= declarations

    by_name, anywhere = collections.defaultdict(list), set()
    for key, declarations in own.items():
        name = key.split("(")[0]
        by_name[name] += [parameters(one) for one in declarations]
        anywhere.add(name.split(".")[-1])
    left_out = [line.split("|")[0].strip() for line in open(LEFT_OUT) if "|" in line and not line.startswith("#")] if os.path.exists(LEFT_OUT) else []
    used, count = set(), collections.Counter()
    for key in sorted(apples):
        name = key.split("(")[0]
        labels = [one for one in key[len(name) + 1:-1].split(":") if one]
        if key in own or any(one is not None and covers(one, labels) for one in by_name[name]):
            continue
        # The types of texts that Foundation has only on Apple's systems.
        if all("LocalizedStringResource" in one for one in apples[key]):
            continue
        pattern = next((one for one in left_out if fnmatch.fnmatchcase(key, one)), None)
        if pattern:
            used.add(pattern)
            continue
        kind = "conformance" if ": " in key else "overload" if name in by_name and by_name[name] else "elsewhere" if name.split(".")[-1] in anywhere else "missing"
        count[kind] += 1
        print(f"{kind}\t{key}\t{' '.join(sorted(apples[key])[0].split())}")
    for pattern in left_out:
        if pattern not in used:
            print(f"unused\t{pattern}")
    print(dict(count), file=sys.stderr)


main()
