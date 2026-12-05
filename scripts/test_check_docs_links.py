#!/usr/bin/env python3
"""Self-tests for scripts/check_docs_links.py (Sprint 36 S6).

Run with::

    python3 -m unittest scripts.test_check_docs_links
    # or
    python3 scripts/test_check_docs_links.py

The pre-commit hook `scripts-self-tests` runs them, with every other
``scripts/test_*.py``, in CI's pre-commit job. Each test writes a small
built site into a temporary directory and checks it.
"""

from __future__ import annotations

import contextlib
import io
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import check_docs_links as checker  # noqa: E402


class SiteCase(unittest.TestCase):
    def setUp(self) -> None:
        self._dir = tempfile.TemporaryDirectory()
        self.site = self._dir.name

    def tearDown(self) -> None:
        self._dir.cleanup()

    def write(self, rel: str, text: str = "") -> None:
        path = os.path.join(self.site, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as handle:
            handle.write(text)

    def findings(self) -> list[str]:
        return [str(finding) for finding in checker.check_site(self.site)]


class CleanSiteTests(SiteCase):
    def test_a_site_whose_links_resolve_has_no_finding(self) -> None:
        self.write(
            "index.html",
            '<a href="/guides/a.html#steps">a</a> <a href="guides/a.html">a</a>'
            '<a href="#top" id="top">top</a> <img src="/shot.png" alt="">'
            '<link rel="stylesheet" href="/styles.css"><script src="/app.js"></script>'
            '<picture><source srcset="/shot-dark.png 1x, /shot-dark@2.png 2x"></picture>'
            '<a href="https://example.com/x">outside</a> <a href="mailto:a@example.com">m</a>'
            '<a href="/de/">de</a>',
        )
        self.write("guides/a.html", '<h2 id="steps">Steps</h2><a href="../index.html#top">back</a>')
        self.write("de/index.html", "<p>de</p>")
        for name in ("shot.png", "shot-dark.png", "shot-dark@2.png", "styles.css", "app.js"):
            self.write(name)

        self.assertEqual(self.findings(), [])

    def test_a_link_to_the_sites_own_domain_is_checked_as_internal(self) -> None:
        self.write("index.html", '<a href="https://portfolixir.app/missing.html">x</a>')

        self.assertEqual(
            self.findings(),
            ["index.html: https://portfolixir.app/missing.html: no file missing.html in the site"],
        )


class BrokenSiteTests(SiteCase):
    def test_a_missing_page_is_named(self) -> None:
        self.write("index.html", '<a href="/guides/gone.html">gone</a>')

        self.assertEqual(
            self.findings(), ["index.html: /guides/gone.html: no file guides/gone.html in the site"]
        )

    def test_a_missing_anchor_is_named(self) -> None:
        self.write("index.html", '<a href="/a.html#nowhere">x</a> <a href="#also-nowhere">y</a>')
        self.write("a.html", '<h2 id="somewhere">s</h2>')

        self.assertEqual(
            self.findings(),
            [
                "index.html: /a.html#nowhere: a.html has no id nowhere",
                "index.html: #also-nowhere: index.html has no id also-nowhere",
            ],
        )

    def test_a_missing_image_and_a_missing_srcset_file_are_named(self) -> None:
        self.write(
            "de/page.html",
            '<img src="../shots/a.png" alt=""><source srcset="/shots/b.png 2x">',
        )

        self.assertEqual(
            self.findings(),
            [
                "de/page.html: ../shots/a.png: no file shots/a.png in the site",
                "de/page.html: /shots/b.png: no file shots/b.png in the site",
            ],
        )

    def test_a_link_out_of_the_site_is_named(self) -> None:
        self.write("decisions/0058.html", '<a href="../../_bmad-output/plan.md">plan</a>')

        self.assertEqual(
            self.findings(),
            ["decisions/0058.html: ../../_bmad-output/plan.md: leaves the site"],
        )

    def test_the_command_fails_and_lists_every_finding(self) -> None:
        self.write("index.html", '<a href="/gone.html">gone</a>')

        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            status = checker.main([self.site])

        self.assertEqual(status, 1)
        self.assertIn("index.html: /gone.html: no file gone.html in the site", out.getvalue())

    def test_a_clean_run_passes(self) -> None:
        self.write("index.html", '<a href="/index.html">home</a>')

        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            status = checker.main([self.site])

        self.assertEqual(status, 0)

    def test_no_built_site_is_a_failure_not_a_pass(self) -> None:
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            status = checker.main([os.path.join(self.site, "none")])

        self.assertEqual(status, 2)


if __name__ == "__main__":
    unittest.main()
