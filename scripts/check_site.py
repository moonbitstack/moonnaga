#!/usr/bin/env python3
# Copyright 2026 Leo Cheng
# SPDX-License-Identifier: Apache-2.0
"""Check the pages under docs/ against the rules the site is held to.

These are the rules that cannot be seen by running the compiler: the language of the
document, the way a page is reached from any other, the scrollbars, what may be
selected, and the fact that the demo on the landing page runs this library rather than
a second copy of its logic. Every failure names the file and the line.

Usage: python scripts/check_site.py [file ...]
"""

import re
import sys
from html.parser import HTMLParser
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
PAGES = ["index.html", "guide.html", "api.html"]
STYLES = ["palette.css", "canvas.css", "colonnade.css"]
FOLIO_STYLES = STYLES + ["folio.css"]
REPO = "https://github.com/moonbitstack/moonnaga"

problems = []


def fail(where, message):
    problems.append(f"{where}: {message}")


class Page(HTMLParser):
    """What a page declares: its links, its images, its scripts, its ids."""

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.lang = None
        self.title = None
        self.icons = []
        self.hrefs = []
        self.srcs = []
        self.stylesheets = []
        self.ids = set()
        self.pres = 0
        self.selectable = 0
        self._in_title = False

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "html":
            self.lang = attrs.get("lang")
        if tag == "title":
            self._in_title = True
        if tag == "link" and attrs.get("rel") == "icon":
            self.icons.append(attrs.get("href", ""))
        if tag == "link" and attrs.get("rel") == "stylesheet":
            self.stylesheets.append(attrs.get("href", ""))
        if tag == "a" and attrs.get("href"):
            self.hrefs.append(attrs["href"])
        if tag in {"img", "script", "source"} and attrs.get("src"):
            self.srcs.append(attrs["src"])
        if attrs.get("id"):
            self.ids.add(attrs["id"])
        if tag == "pre":
            self.pres += 1
        if "data-selectable" in attrs:
            self.selectable += 1

    def handle_endtag(self, tag):
        if tag == "title":
            self._in_title = False

    def handle_data(self, data):
        if self._in_title:
            self.title = (self.title or "") + data.strip()


def read(path):
    return path.read_text(encoding="utf-8")


def rule_declarations(css):
    """Every declaration of every rule, with the selector that owns it."""
    for match in re.finditer(r"([^{}\n][^{}]*)\{([^{}]*)\}", css):
        selector = match.group(1).strip()
        body = match.group(2)
        if selector.startswith("@"):
            continue
        yield selector, body


def check_page(name):
    path = DOCS / name
    if not path.exists():
        fail(name, "missing")
        return
    page = Page()
    page.feed(read(path))
    text = read(path)

    if page.lang != "en":
        fail(name, f'<html lang="{page.lang}">, want "en"')
    if not page.title:
        fail(name, "no <title>")
    if not page.icons:
        fail(name, "no <link rel=\"icon\">")
    for icon in page.icons:
        if not icon.endswith("logo.svg"):
            fail(name, f"favicon is {icon}, want ./assets/logo.svg")

    for dest in ["./", "./guide.html", "./api.html", "./#atelier"]:
        if dest not in page.hrefs:
            fail(name, f"no link to {dest}")
    if REPO not in page.hrefs:
        fail(name, "no link back to the repository")

    styles = [s.replace("./styles/", "") for s in page.stylesheets]
    want = FOLIO_STYLES if name != "index.html" else STYLES
    if styles != want:
        fail(name, f"stylesheets are {styles}, want {want}")

    for src in page.srcs:
        if src.startswith(("http://", "https://")):
            fail(name, f"script or image from {src}: nothing is fetched at load")
        target = (DOCS / src).resolve()
        if not target.exists() and "engine/" not in src:
            fail(name, f"{src} does not exist")

    if "viewport" not in text:
        fail(name, "no viewport meta")

    # The compiler studio is the library itself, compiled to JavaScript.
    if name == "index.html":
        lab = read(DOCS / "scripts" / "atelier.js")
        if 'from "../engine/moonnaga.js"' not in lab and '"../engine/moonnaga.js"' not in lab:
            fail(name, "the studio does not load docs/engine/moonnaga.js")
        browser = ROOT / "src" / "examples" / "browser" / "main.mbt"
        if '#export_name("compile_shader")' not in read(browser):
            fail(name, "src/examples/browser no longer exports compile_shader")

    # gen_api.py rewrites these two numbers in place; without them the page drifts.
    if name == "index.html":
        if 'id="m-ver"' not in text or 'id="m-pkgs"' not in text:
            fail(name, "gen_api.py needs #m-ver and #m-pkgs")

    # A code block with words in it is either compiled by check_snippets.py or marked
    # as prose. An empty <pre> is a live output field and holds nothing yet.
    for match in re.finditer(r"<pre\b([^>]*)>(.*?)</pre>", text, re.S):
        body = re.sub(r"<[^>]+>", "", match.group(2)).strip()
        attrs = match.group(1)
        if body and "data-lang=" not in attrs and "data-nocheck" not in attrs:
            line = text[: match.start()].count("\n") + 1
            fail(f"{name}:{line}", "<pre> declares neither data-lang nor data-nocheck")


def check_css():
    problems_before = len(problems)
    for css_name in FOLIO_STYLES:
        path = DOCS / "styles" / css_name
        if not path.exists():
            fail(f"styles/{css_name}", "missing")
            continue
        css = read(path)

        # A single-side rule beside a radius bends into a bracket; the site uses neither.
        for selector, body in rule_declarations(css):
            sides = re.findall(r"border-(?:left|right|top|bottom)\s*:", body)
            if sides and re.search(r"\bborder-radius\s*:", body):
                fail(f"styles/{css_name}", f"{selector} pairs a single-side border with a radius")

        # Chrome drops the webkit pseudo the moment the standard properties are set, so
        # they may appear only inside `@supports not selector(::-webkit-scrollbar)`.
        gate = css.find("@supports not selector(::-webkit-scrollbar)")
        if gate >= 0:
            start = css.find("{", gate)
            depth, end = 0, len(css)
            for i in range(start, len(css)):
                if css[i] == "{":
                    depth += 1
                elif css[i] == "}":
                    depth -= 1
                    if depth == 0:
                        end = i
                        break
            outside = css[:start] + css[end:]
        else:
            outside = css
        for stray in re.finditer(r"scrollbar-(?:width|color)\s*:", outside):
            line = outside[: stray.start()].count("\n") + 1
            fail(f"styles/{css_name}:{line}", "scrollbar-width or scrollbar-color outside the @supports branch")

    if len(problems) == problems_before:
        print("styles: no single-side radius, scrollbars are gated")


def check_scrollbars():
    base = read(DOCS / "styles" / "palette.css")
    if "::-webkit-scrollbar" not in base:
        fail("styles/palette.css", "no custom scrollbar")
    if "html::-webkit-scrollbar-thumb" not in base:
        fail("styles/palette.css", "the page scrollbar is not styled")
    for inner in ["pre::-webkit-scrollbar", "textarea::-webkit-scrollbar"]:
        if inner not in base:
            fail("styles/palette.css", f"{inner} is not styled; inner scrollers fall back to the default")
    print("scrollbars: page and inner scrollers are custom")


def check_assets():
    ignore = read(ROOT / ".gitignore")
    if "docs/engine/" not in ignore:
        fail(".gitignore", "docs/engine/ is not ignored; the built engine must not be committed")
    logo = DOCS / "assets" / "logo.svg"
    if not logo.exists():
        fail("assets/logo.svg", "missing")
    else:
        svg = read(logo)
        if "viewBox" not in svg:
            fail("assets/logo.svg", "no viewBox")
        if "currentColor" in svg:
            fail("assets/logo.svg", "currentColor does not survive being used as a favicon")
    readme = read(ROOT / "README.md")
    if "docs/assets/logo.svg" not in readme:
        fail("README.md", "the logo is not shown at the top")


def main():
    wanted = sys.argv[1:] or PAGES
    for name in wanted:
        check_page(name)
    if not sys.argv[1:]:
        check_css()
        check_scrollbars()
        check_assets()

    if problems:
        for line in problems:
            print(f"error: {line}")
        print(f"\n{len(problems)} problem(s)")
        return 1
    print(f"site: {len(wanted)} page(s) conform")
    return 0


if __name__ == "__main__":
    sys.exit(main())
