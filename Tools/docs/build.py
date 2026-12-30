#!/usr/bin/env python3
"""Makes the documentation site from the guides in docs/, with DocC.

    python3 Tools/docs/build.py <output folder> [--base-path docs]

The guides stay as they are read on GitHub. Their links to each other become DocC's, and those to other files of
the repository go to GitHub. A warning of DocC, such as a link to a heading that isn't there, is an error.
Needs `docc`, which is part of Xcode and of Swift's toolchain for Linux.
"""

import argparse
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GITHUB = "https://github.com/vindhyadatascience/TepUI"
SITE = "https://tepuiui.com"
GUIDES = [*sorted((ROOT / "docs").glob("*.md")), ROOT / "docs/conformance/COMPATIBILITY_MATRIX.md"]
FENCE = re.compile(r"(^```.*?^```$)", re.M | re.S)


def headings(guide):
    """The headings of a guide, by the anchors that GitHub gives them."""
    found = {}
    for heading in re.findall(r"^#+ (.+)$", FENCE.sub("", guide.read_text(encoding="utf-8")), re.M):
        plain = re.sub(r"\[([^]]*)\]\([^)]*\)|[`*]", r"\1", heading)
        found[re.sub(r"[^\w\- ]", "", plain.lower()).replace(" ", "-")] = plain
    return found


def article(guide):
    def link(match):
        text, target = match.groups()
        if re.match(r"https?:|mailto:", target):
            return match[0]
        path, _, anchor = target.partition("#")
        file = (guide.parent / path).resolve() if path else guide
        if file in GUIDES:
            if anchor and anchor not in headings(file):
                sys.exit(f"{guide.name}: no heading for {target}")
            return f"[{text}](doc:{file.stem}{'#' + headings(file)[anchor].replace(' ', '-') if anchor else ''})"
        if not file.exists():
            sys.exit(f"{guide.name}: no file for {target}")
        kind = "tree" if file.is_dir() else "blob"
        return f"[{text}]({GITHUB}/{kind}/main/{file.relative_to(ROOT)}{'#' + anchor if anchor else ''})"

    parts = FENCE.split(guide.read_text(encoding="utf-8"))
    for index in range(0, len(parts), 2):  # what isn't code
        text = re.sub(r"<!--.*?-->\n*", "", parts[index], flags=re.S).replace("<br>", " ")
        parts[index] = re.sub(r"\[([^]]*)\]\(([^)\s]*)\)", link, text)
    return "".join(parts)


def main():
    options = argparse.ArgumentParser()
    options.add_argument("output", type=Path)
    options.add_argument("--base-path", default="docs", help="the folder of the site that the pages will be in")
    options = options.parse_args()
    options.output.parent.mkdir(parents=True, exist_ok=True)
    docc = ["xcrun", "docc"] if sys.platform == "darwin" else ["docc"]
    with tempfile.TemporaryDirectory() as folder:
        catalog = Path(folder) / "TepUI.docc"
        catalog.mkdir()
        shutil.copy(Path(__file__).with_name("TepUI.md"), catalog)
        theme = Path(__file__).with_name("theme-settings.json")
        if theme.exists():
            shutil.copy(theme, catalog)
        for guide in GUIDES:
            (catalog / guide.name).write_text(article(guide), encoding="utf-8")
        subprocess.run(
            [
                *docc, "convert", str(catalog), "--output-path", str(options.output),
                "--fallback-display-name", "TepUI", "--fallback-bundle-identifier", "dev.tepui.TepUI",
                "--transform-for-static-hosting", "--experimental-transform-for-static-hosting-with-content",  # for search
                "--hosting-base-path", options.base_path, "--warnings-as-errors",
            ],
            check=True,
        )
    # Every page of the site, for search engines.
    site = options.output.parent
    pages = sorted(page.parent.relative_to(site).as_posix() for page in site.rglob("index.html") if page.parent != options.output)
    urls = "".join(f"<url><loc>{SITE}/{'' if page == '.' else page + '/'}</loc></url>\n" for page in pages)
    (site / "sitemap.xml").write_text(
        f'<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n{urls}</urlset>\n')


if __name__ == "__main__":
    main()
