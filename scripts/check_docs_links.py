#!/usr/bin/env python3
"""Check every internal link of the built documentation site (Sprint 36 S6).

Usage::

    python3 scripts/check_docs_links.py _site

CI's ``docs-site`` job builds the site from ``docs/`` with Jekyll into
``_site`` and runs this over it. For every HTML file of the built site it
reads each ``href`` and ``src`` and every URL of a ``srcset``, and fails,
naming each, when an internal one:

  * names a file the site does not have (a page, a picture, a stylesheet,
    a script);
  * names an ``#anchor`` that no element of its target page carries as an
    ``id`` (or an ``a`` as a ``name``);
  * leaves the site, such as ``../../_bmad-output/...`` from an ADR, which
    resolves above the site's root.

A link is internal when it has no scheme, or when it is on the site's own
domain (``portfolixir.app``). Every other link (another site, ``mailto:``)
is left alone: the check makes no network call.

Exit status: 0 when every link resolves, 1 when one does not, 2 when there
is no built site to check.
"""

from __future__ import annotations

import os
import posixpath
import sys
from dataclasses import dataclass
from html.parser import HTMLParser
from urllib.parse import unquote, urlsplit

SITE_HOSTS = {"portfolixir.app", "www.portfolixir.app"}


@dataclass(frozen=True)
class Finding:
    page: str
    link: str
    reason: str

    def __str__(self) -> str:
        return f"{self.page}: {self.link}: {self.reason}"


class _Page(HTMLParser):
    """The links and the ids of one HTML page."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.links: list[str] = []
        self.ids: set[str] = set()

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        values = {name: value for name, value in attrs if value is not None}
        if "id" in values:
            self.ids.add(values["id"])
        if tag == "a" and "name" in values:
            self.ids.add(values["name"])
        for name in ("href", "src"):
            if name in values and tag != "base":
                self.links.append(values[name])
        if "srcset" in values:
            for candidate in values["srcset"].split(","):
                url = candidate.strip().split(" ")[0]
                if url:
                    self.links.append(url)

    handle_startendtag = handle_starttag


def _read(path: str) -> _Page:
    page = _Page()
    with open(path, encoding="utf-8", errors="replace") as handle:
        page.feed(handle.read())
    page.close()
    return page


def _html_files(site: str) -> list[str]:
    found = []
    for root, _dirs, files in os.walk(site):
        for name in files:
            if name.endswith(".html"):
                found.append(os.path.relpath(os.path.join(root, name), site).replace(os.sep, "/"))
    return sorted(found)


def _target(page: str, link: str) -> tuple[str | None, str | None, bool]:
    """The site-relative file and the anchor `link` names from `page`.

    Answers (file, anchor, internal); file is None when the link leaves the
    site, and internal is False for a link the check leaves alone.
    """
    parts = urlsplit(link)
    if parts.scheme or parts.netloc:
        if parts.scheme in ("http", "https", "") and parts.netloc in SITE_HOSTS:
            path = parts.path or "/"
        else:
            return None, None, False
    else:
        path = parts.path

    anchor = unquote(parts.fragment) if parts.fragment else None

    if path == "":
        return page, anchor, True

    path = unquote(path)
    if path.startswith("/"):
        joined = path
    else:
        joined = posixpath.join("/" + posixpath.dirname(page), path)

    # Above the site's root: normpath of "/a/../../b" stays at "/b", so the
    # climb is counted by hand.
    depth = 0
    for segment in joined.split("/"):
        if segment == "..":
            depth -= 1
            if depth < 0:
                return None, anchor, True
        elif segment not in ("", "."):
            depth += 1

    resolved = posixpath.normpath(joined).lstrip("/")
    if joined.endswith("/") or resolved == "":
        resolved = posixpath.join(resolved, "index.html") if resolved else "index.html"
    return resolved, anchor, True


def check_site(site: str) -> list[Finding]:
    """Every internal link of the built site at `site` that does not resolve."""
    pages = {rel: _read(os.path.join(site, rel)) for rel in _html_files(site)}
    findings: list[Finding] = []

    for rel, page in pages.items():
        for link in page.links:
            if link == "#":
                continue
            target, anchor, internal = _target(rel, link)
            if not internal:
                continue
            if target is None:
                findings.append(Finding(rel, link, "leaves the site"))
                continue
            if not os.path.isfile(os.path.join(site, target)):
                findings.append(Finding(rel, link, f"no file {target} in the site"))
                continue
            if anchor and target.endswith(".html") and anchor not in pages[target].ids:
                findings.append(Finding(rel, link, f"{target} has no id {anchor}"))

    return findings


def main(argv: list[str] | None = None) -> int:
    args = sys.argv[1:] if argv is None else argv
    site = args[0] if args else "_site"

    if not os.path.isfile(os.path.join(site, "index.html")):
        print(f"check_docs_links: no built site at {site} (build it with Jekyll first)", file=sys.stderr)
        return 2

    findings = check_site(site)
    if findings:
        print(f"check_docs_links: {len(findings)} link(s) of the built site do not resolve:", file=sys.stderr)
        for finding in findings:
            print(f"  {finding}", file=sys.stderr)
        return 1

    print(f"check_docs_links: every internal link of {len(_html_files(site))} pages resolves")
    return 0


if __name__ == "__main__":
    sys.exit(main())
