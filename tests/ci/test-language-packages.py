#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# ci/language-packages.sh with a stand-in gh, which keeps a release's files
# as a directory: test-language-packages.py SOURCE_DIR
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest

SOURCE = pathlib.Path(sys.argv.pop(1))
GH = """#!/bin/sh
case "$1 $2" in
"release view") ls "$RELEASES/$3" ;;
"release upload") cp "$4" "$RELEASES/$3/" ;;
*) exit 1 ;;
esac
"""
PACKAGES = ["latin", "latin-experimental", "cyrillic", "greek", "chinese"]


def rpm(package, version):
    return f"parrotfish-keyboard-languages-{package}-{version}-1.noarch.rpm"


class LanguagePackages(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = pathlib.Path(tmp.name)
        for d in ("ci", "tools/data", "data", "bin", "rpms", "releases/languages-9", "releases/languages-10", "releases/chinese-3"):
            (self.dir / d).mkdir(parents=True)
        shutil.copy(SOURCE / "ci/language-packages.sh", self.dir / "ci")
        for script in ("languages-release.py", "chinese-release.py"):
            shutil.copy(SOURCE / "tools/data" / script, self.dir / "tools/data")
        self.pin({"it": {"tag": "languages-10"}, "en": {"tag": "languages-9"}})
        self.pin_chinese()
        (self.dir / "bin/gh").write_text(GH)
        (self.dir / "bin/gh").chmod(0o755)
        for name in [rpm(p, "2.0.0") for p in PACKAGES] + ["parrotfish-keyboard-2.0.0-1.aarch64.rpm"]:
            (self.dir / "rpms" / name).touch()

    def pin(self, languages, repository="owner/name"):
        base = f"https://github.com/{repository}/releases/download"
        (self.dir / "data/dictionaries.json").write_text(json.dumps({"base": base, "languages": languages}))

    def pin_chinese(self, repository="owner/name"):
        base = f"https://github.com/{repository}/releases/download"
        (self.dir / "data/chinese.json").write_text(json.dumps({"base": base, "tag": "chinese-3"}))

    def run_script(self, *args, cwd=None):
        env = dict(os.environ, PATH=f"{self.dir}/bin:{os.environ['PATH']}", RELEASES=f"{self.dir}/releases",
                   GITHUB_REPOSITORY="owner/name")
        return subprocess.run([self.dir / "ci/language-packages.sh", *args], env=env, cwd=cwd, capture_output=True,
                              text=True)

    def attach(self):
        return self.run_script("attach", str(self.dir / "rpms")).returncode

    def files(self, release):
        return {f.name for f in (self.dir / "releases" / release).iterdir()}

    def test_newest_releases(self):
        self.assertEqual(self.attach(), 0)
        self.assertEqual(self.files("languages-10"), {rpm(p, "2.0.0") for p in PACKAGES if p != "chinese"})
        self.assertEqual(self.files("chinese-3"), {rpm("chinese", "2.0.0")})
        self.assertEqual(self.files("languages-9"), set())

    def test_only_missing_packages(self):
        there = {rpm("latin-experimental", "1.9.0"), rpm("greek", "1.9.0"), "it.pfd.gz"}
        for name in there:
            (self.dir / "releases/languages-10" / name).touch()
        self.assertEqual(self.attach(), 0)
        self.assertEqual(self.files("languages-10"), there | {rpm("latin", "2.0.0"), rpm("cyrillic", "2.0.0")})

    def test_unknown_release(self):
        (self.dir / "releases/languages-10").rmdir()
        self.assertNotEqual(self.attach(), 0)

    def test_no_packages(self):
        for f in (self.dir / "rpms").glob("*.noarch.rpm"):
            f.unlink()
        self.assertNotEqual(self.attach(), 0)

    def test_nothing_pinned(self):
        self.pin({})
        self.assertNotEqual(self.attach(), 0)
        self.assertNotEqual(self.run_script("links").returncode, 0)
        self.assertEqual(self.files("languages-10"), set())

    def test_usage(self):
        for args in [(), ("attach",), ("upload", "rpms")]:
            out = self.run_script(*args)
            self.assertEqual(out.returncode, 1)
            self.assertIn("Usage", out.stderr)

    def test_relative_dir(self):
        self.assertEqual(self.run_script("attach", ".", cwd=self.dir / "rpms").returncode, 0)
        self.assertEqual(len(self.files("languages-10")), 4)

    def test_links(self):
        out = self.run_script("links")
        self.assertEqual(out.returncode, 0)
        for tag in ("languages-10", "chinese-3"):
            self.assertIn(f"[{tag}](https://github.com/owner/name/releases/tag/{tag})", out.stdout)

    # A fork whose dictionaries are another repository's releases: the notes
    # link there, and there is nothing to add them to here.
    def test_links_to_the_repository_that_has_the_packages(self):
        self.pin({"it": {"tag": "languages-10"}}, "original/project")
        self.pin_chinese("original/project")
        out = self.run_script("links")
        self.assertEqual(out.returncode, 0)
        for tag in ("languages-10", "chinese-3"):
            self.assertIn(f"[{tag}](https://github.com/original/project/releases/tag/{tag})", out.stdout)
        self.assertNotIn("owner/name", out.stdout)

    def test_nothing_attached_to_another_repositorys_releases(self):
        self.pin({"it": {"tag": "languages-4"}}, "original/project")
        self.pin_chinese("original/project")
        out = self.run_script("attach", str(self.dir / "rpms"))
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertIn("original/project", out.stdout)
        self.assertEqual(self.files("languages-10") | self.files("chinese-3"), set())

    def test_own_releases_beside_another_repositorys(self):
        self.pin_chinese("original/project")
        self.assertEqual(self.attach(), 0)
        self.assertEqual(len(self.files("languages-10")), 4)
        self.assertEqual(self.files("chinese-3"), set())


unittest.main()
