#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
"""The daily check for a newer release (update/sfupdate-check), with GitHub,
rpm, dconf and the notifications replaced:

usage: test-update-check.py SOURCE_DIR
"""
import importlib.machinery
import importlib.util
import io
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.error
from unittest import mock

SOURCE = pathlib.Path(sys.argv.pop(1))
UPDATE = SOURCE / "update"
REPO = "Bigisoft/parrotfish-keyboard"
API = f"https://api.github.com/repos/{REPO}/releases"
PKG = "parrotfish-keyboard"


def release(tag, draft=False, prerelease=False, url=None):
    return {"tag_name": tag, "draft": draft, "prerelease": prerelease,
            "html_url": url or f"https://github.com/{REPO}/releases/tag/{tag}"}


class Check(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = pathlib.Path(tmp.name)
        repos = self.tmp / "repos.d"
        repos.mkdir()
        (repos / PKG).write_text((UPDATE / f"{PKG}.repo").read_text(encoding="utf-8"), encoding="utf-8")
        with mock.patch.dict(os.environ, {"SFUPDATE_DIR": str(repos), "XDG_CACHE_HOME": str(self.tmp / "cache")}):
            loader = importlib.machinery.SourceFileLoader("sfupdate_check", str(UPDATE / "sfupdate-check"))
            self.m = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
            loader.exec_module(self.m)
        self.installed = "1.6.2.5"
        self.latest = release("v1.6.2.5")   # or an exception, or bytes
        self.releases = []
        self.dconf = {}
        self.notices = []                   # (summary, replaces, hints)
        self.closed = []
        self.requests = []

    # ----- the stand-ins -----

    def run_command(self, argv, **kwargs):
        out, code = "", 0
        if argv[0] == "rpm":
            if self.installed is None:
                code = 1
            else:
                out = self.installed
        elif argv[0] == "dconf":
            if argv[1] == "read":
                out = self.dconf.get(argv[2], "")
            elif argv[1] == "write":
                self.dconf[argv[2]] = argv[3]
            else:
                self.dconf.pop(argv[2], None)
        elif "org.freedesktop.Notifications.Notify" in argv:
            args = argv[argv.index("--") + 1:]
            self.notices.append((args[3], int(args[1]), args[6]))
            out = f"(uint32 {100 + len(self.notices)},)\n"
        else:
            self.closed.append(int(argv[-1]))
        return subprocess.CompletedProcess(argv, code, out, "")

    def urlopen(self, request, timeout):
        self.requests.append(request)
        answer = self.releases if "?" in request.full_url else self.latest
        if isinstance(answer, Exception):
            try:
                raise answer
            finally:
                # or the exception's traceback keeps itself, and with it the
                # checker's lock, until the next garbage collection
                del answer
        return io.BytesIO(answer if isinstance(answer, bytes) else json.dumps(answer).encode())

    def check(self, now=True):
        argv = ["sfupdate-check"] + (["--now"] if now else [])
        with mock.patch.object(self.m.subprocess, "run", self.run_command), \
                mock.patch.object(self.m.urllib.request, "urlopen", self.urlopen), \
                mock.patch.object(sys, "argv", argv), \
                mock.patch("sys.stdout", io.StringIO()), mock.patch("sys.stderr", io.StringIO()):
            self.m.main()

    def state(self):
        return json.loads((self.tmp / "cache/sfupdate/state.json").read_text())

    def summaries(self):
        return [n[0] for n in self.notices]

    def http_error(self, code):
        return urllib.error.HTTPError(API + "/latest", code, "error", None, None)

    # ----- versions -----

    def test_newer_versions_are_reported(self):
        for installed, tag in (("1.6.2.5", "v1.6.2.6"), ("1.6.2.5", "v1.6.3"), ("1.6.2", "v1.6.2.5"),
                               ("1.6.2.9", "v1.6.2.10")):
            with self.subTest(installed=installed, tag=tag):
                self.setUp()
                self.installed, self.latest = installed, release(tag)
                self.check()
                self.assertEqual(self.summaries(), [f"Update available: Parrotfish Keyboard {tag[1:]}"])
                self.assertEqual(self.dconf[f"/apps/sfupdate/available/{PKG}"], f"'{tag[1:]}'")

    def test_same_or_older_versions_are_not(self):
        for installed, tag in (("1.6.2.5", "v1.6.2.5"), ("1.6.2.5", "v1.6.2"), ("1.6.3", "v1.6.2.5")):
            with self.subTest(installed=installed, tag=tag):
                self.setUp()
                self.installed, self.latest = installed, release(tag)
                self.check()
                self.assertEqual(self.notices, [])

    def test_tap_opens_the_release_page(self):
        self.latest = release("v1.6.2.6")
        self.check()
        action = self.m.qvariant_stringlist([f"https://github.com/{REPO}/releases/tag/v1.6.2.6"])
        self.assertIn(action, self.notices[0][2])
        self.assertIn("x-nemo-remote-action-default", self.notices[0][2])

    def test_a_page_outside_the_repository_is_refused(self):
        self.latest = release("v1.6.2.6", url="https://github.com/ccontino84/parrotfish-keyboard/releases/tag/v1.6.3")
        self.check()
        self.assertEqual(self.notices, [])

    # ----- releases that are not keyboard versions -----

    def test_language_releases_are_never_versions(self):
        for tag in ("languages-4", "chinese-1"):
            with self.subTest(tag=tag):
                self.setUp()
                self.latest = release(tag)
                self.releases = [release(tag), release("languages-3")]
                self.check()
                self.assertEqual(self.notices, [])
                self.assertNotIn("failed", self.state())
                self.assertIn("checked", self.state())

    def test_keyboard_release_behind_a_language_release(self):
        self.latest = release("languages-4")
        self.releases = [release("languages-4"), release("v1.6.2.6"), release("chinese-1"), release("v1.6.3"),
                         release("v1.7", draft=True), release("v1.8", prerelease=True), release("v1.9~rc1")]
        self.check()
        self.assertEqual(self.summaries(), ["Update available: Parrotfish Keyboard 1.6.3"])
        self.assertEqual([r.full_url for r in self.requests], [API + "/latest", API + "?per_page=100"])

    def test_no_published_release(self):
        self.latest = self.http_error(404)
        self.check()
        self.assertEqual(self.notices, [])
        self.assertNotIn("failed", self.state())

    # ----- no answer -----

    def test_no_network_and_a_failing_api(self):
        for answer in (urllib.error.URLError("no network"), self.http_error(403), self.http_error(500),
                       b"<html>", {"message": "rate limited"}):
            with self.subTest(answer=answer):
                self.setUp()
                self.latest, self.releases = answer, answer
                self.check()
                self.assertEqual(self.notices, [])
                self.assertIn("failed", self.state())
                self.assertNotIn("checked", self.state())

    def test_retries_after_an_hour_not_before(self):
        self.latest = urllib.error.URLError("no network")
        self.check(now=False)
        self.latest = release("v1.6.2.6")
        self.check(now=False)
        self.assertEqual(len(self.requests), 1)
        with mock.patch.object(self.m.time, "time", return_value=time.time() + 3601):
            self.check(now=False)
        self.assertEqual(len(self.notices), 1)

    # ----- once per version, once a day -----

    def test_asks_once_a_day(self):
        self.check(now=False)
        self.check(now=False)
        self.assertEqual(len(self.requests), 1)
        with mock.patch.object(self.m.time, "time", return_value=time.time() + 21 * 3600):
            self.check(now=False)
        self.assertEqual(len(self.requests), 2)

    def test_one_notification_per_version(self):
        self.latest = release("v1.6.2.6")
        self.check()
        self.check()
        self.assertEqual(len(self.notices), 1)
        self.latest = release("v1.6.3")
        self.check()
        self.assertEqual(len(self.notices), 2)
        self.assertEqual(self.notices[1][1], 101, "replaces the older notice")

    def test_installed_update_withdraws_the_notice(self):
        self.latest = release("v1.6.2.6")
        self.check(now=False)
        self.installed = "1.6.2.6"
        self.check(now=False)
        self.assertEqual(self.closed, [101])
        self.assertNotIn(f"/apps/sfupdate/available/{PKG}", self.dconf)

    # ----- off, removed, privacy -----

    def test_off_switch(self):
        self.dconf["/apps/sfupdate/enabled"] = "false"
        self.latest = release("v1.6.2.6")
        self.check()
        self.assertEqual((self.requests, self.notices), ([], []))

    def test_removed_keyboard_is_not_checked(self):
        self.installed = None
        self.check()
        self.assertEqual((self.requests, self.notices), ([], []))

    def test_only_github_and_nothing_personal(self):
        self.check()
        request = self.requests[0]
        self.assertEqual(request.full_url, API + "/latest")
        self.assertIsNone(request.data)
        self.assertEqual(dict(request.header_items()),
                         {"Accept": "application/vnd.github+json", "User-agent": "sfupdate"})


class Files(unittest.TestCase):
    def test_registers_the_fork(self):
        self.assertEqual((UPDATE / f"{PKG}.repo").read_text(encoding="utf-8").split(None, 2),
                         [PKG, REPO, "Parrotfish Keyboard\n"])

    def test_timer_runs_the_installed_checker(self):
        service = (UPDATE / f"{PKG}-update.service").read_text(encoding="utf-8")
        self.assertIn(f"ExecStart=/usr/libexec/{PKG}/sfupdate-check\n", service)
        timer = (UPDATE / f"{PKG}-update.timer").read_text(encoding="utf-8")
        self.assertIn(f"Unit={PKG}-update.service\n", timer)


if __name__ == "__main__":
    unittest.main()
