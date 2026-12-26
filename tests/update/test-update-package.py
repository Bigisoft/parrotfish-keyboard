#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
"""The package's side of the update check: its files, and its scriptlets run
by sh with the system's commands replaced. The original project's package has
the same name, so installing it over this one must take the timer away:

usage: test-update-package.py SOURCE_DIR
"""
import pathlib
import subprocess
import sys
import tempfile
import unittest

SOURCE = pathlib.Path(sys.argv.pop(1))
SPEC = (SOURCE / "rpm/parrotfish-keyboard.spec").read_text(encoding="utf-8")
NAME = "parrotfish-keyboard"
TIMER = f"{NAME}-update.timer"
SERVICE = f"{NAME}-update.service"


def scriptlet(section):
    """The body of the main package's %section."""
    lines = SPEC.split("\n")
    body = []
    for line in lines[lines.index(f"%{section}") + 1:]:
        if line.startswith("%") and not line.startswith("%{"):
            break
        body.append(line)
    return "\n".join(body).replace("%{name}", NAME)


class Scriptlets(unittest.TestCase):
    def run_scriptlet(self, section, count, installed, session=True):
        """The commands called, and whether the timer's enablement is left."""
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            at = root.as_posix()
            unit = root / f"usr/lib/systemd/user/{TIMER}"
            wants = root / f"etc/systemd/user/user-session.target.wants/{TIMER}"
            for path in (unit, wants):
                path.parent.mkdir(parents=True)
                path.write_text("")
            if not installed:
                unit.unlink()
            stubs = root / "bin"
            stubs.mkdir()
            for command in ("systemctl", "systemctl-user", "loginctl"):
                said = "echo '1 100000 defaultuser seat0'" if command == "loginctl" and session else ":"
                (stubs / command).write_text(f'#!/bin/sh\necho "{command} $*" >> "{at}/calls"\n{said}\n')
                (stubs / command).chmod(0o755)
            script = scriptlet(section).replace("/usr/lib/systemd", f"{at}/usr/lib/systemd") \
                                       .replace("/etc/systemd", f"{at}/etc/systemd")
            subprocess.run(["sh", "-e", "-c", script, "scriptlet", str(count)], check=True,
                           env={"PATH": f"{stubs}:/usr/bin:/bin"})
            calls = root / "calls"
            return (calls.read_text().splitlines() if calls.exists() else []), wants.exists()

    def test_install_enables_and_starts(self):
        calls, _ = self.run_scriptlet("post", 1, installed=True)
        self.assertIn(f"systemctl --global enable {TIMER}", calls)
        self.assertIn(f"systemctl-user start {TIMER}", calls)
        self.assertIn(f"systemctl-user start --no-block {SERVICE}", calls)

    def test_install_without_a_session_only_enables(self):
        calls, _ = self.run_scriptlet("post", 1, installed=True, session=False)
        self.assertEqual([c for c in calls if c.startswith("systemctl-user")], [])

    def test_erase_stops_and_disables(self):
        calls, _ = self.run_scriptlet("preun", 0, installed=True)
        self.assertIn(f"systemctl-user stop {TIMER} {SERVICE}", calls)
        self.assertIn(f"systemctl --global disable {TIMER}", calls)

    def test_update_keeps_the_timer(self):
        for section in ("preun", "postun"):
            calls, enabled = self.run_scriptlet(section, 1, installed=True)
            self.assertEqual(calls, [], section)
            self.assertTrue(enabled, section)

    def test_replaced_by_the_original_takes_the_timer_away(self):
        calls, enabled = self.run_scriptlet("postun", 1, installed=False)
        self.assertIn(f"systemctl-user stop {TIMER} {SERVICE}", calls)
        self.assertIn(f"systemctl --global disable {TIMER}", calls)
        self.assertIn("systemctl-user daemon-reload", calls)
        self.assertFalse(enabled)
        self.assertEqual([c for c in calls if "maliit" in c], [], "the new package restarts it")


class Spec(unittest.TestCase):
    def test_files_of_the_update_check(self):
        files = SPEC[SPEC.index("\n%files -f main-excludes.files"):SPEC.index("\n%files languages-latin")]
        for line in ("%{_libexecdir}/%{name}\n", "%{_prefix}/lib/systemd/user/%{name}-update.service",
                     "%{_prefix}/lib/systemd/user/%{name}-update.timer", "%dir %{_datadir}/sfupdate\n",
                     "%dir %{_datadir}/sfupdate/repos.d\n", "%{_datadir}/sfupdate/repos.d/%{name}\n"):
            self.assertIn(line, files)

    def test_requirements_of_the_checker(self):
        for requirement in ("python3-base", "dconf", "glib2"):
            self.assertRegex(SPEC, rf"(?m)^Requires:\s+{requirement}$")


if __name__ == "__main__":
    unittest.main()
