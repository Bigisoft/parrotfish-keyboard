#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# An update applies without restarting the phone: every package of the spec
# restarts the keyboard's service in its %posttrans, and nothing is
# installed that is only read at login (a unit file, a D-Bus service, an
# autostart or environment file). The one exception is the update check's
# user timer, which %post loads and starts itself:
# test-keyboard-restart.py SOURCE_DIR
import pathlib
import re
import sys
import unittest

SOURCE = pathlib.Path(sys.argv.pop(1))
SPEC = (SOURCE / "rpm/parrotfish-keyboard.spec").read_text(encoding="utf-8")
RESTART = "systemctl-user try-restart maliit-server.service || :"
LOGIN_TIME = re.compile(r"systemd/|dbus-1|autostart|/environment|profile\.d|\.service\b|_unitdir|_userunitdir")


UPDATE_UNITS = ["%{_prefix}/lib/systemd/user/%{name}-update.service",
                "%{_prefix}/lib/systemd/user/%{name}-update.timer"]


def packages(spec):
    """The names after %package, "" for the main package."""
    return [""] + re.findall(r"(?m)^%package\s+(\S+)\s*$", spec)


def script(spec, section, package):
    """The commands of a package's %section, or None without one."""
    lines = spec.split("\n")
    header = f"%{section} {package}".strip()
    if header not in lines:
        return None
    commands = []
    for line in lines[lines.index(header) + 1:]:
        if re.match(r"%[a-z]", line):
            break
        if line.strip() and not line.startswith("#"):
            commands.append(line)
    return commands


def without_restart(spec):
    return [p for p in packages(spec) if RESTART not in (script(spec, "posttrans", p) or [])]


class KeyboardRestart(unittest.TestCase):
    def test_every_package_restarts_the_keyboard(self):
        found = packages(SPEC)
        for name in ("", "languages-latin", "languages-chinese"):
            self.assertIn(name, found)
        self.assertEqual(without_restart(SPEC), [])

    # The check itself: a package that lost its restart is named.
    def test_missing_restart_is_found(self):
        for package in packages(SPEC):
            header = f"%posttrans {package}".strip()
            self.assertEqual(without_restart(SPEC.replace(f"{header}\n{RESTART}\n", f"{header}\n")), [package])
            self.assertEqual(without_restart(SPEC.replace(f"{header}\n{RESTART}\n", "")), [package])

    def test_nothing_read_only_at_login(self):
        files = SPEC[SPEC.index("\n%files"):]
        for unit in UPDATE_UNITS:
            self.assertIn(f"\n{unit}\n", files)
            files = files.replace(f"\n{unit}\n", "\n")
        for command in ("daemon-reload", "start %{name}-update.timer"):
            self.assertIn(f"systemctl-user {command}", SPEC)
        self.assertEqual(LOGIN_TIME.findall(files), [])
        for path in SOURCE.rglob("CMakeLists.txt"):
            if path.relative_to(SOURCE).parts[0].startswith("build"):
                continue
            for install in re.findall(r"(?s)\binstall\s*\(.*?\)", path.read_text(encoding="utf-8")):
                self.assertIsNone(LOGIN_TIME.search(install), f"{path}: {install}")


if __name__ == "__main__":
    unittest.main()
