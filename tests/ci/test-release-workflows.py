#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# A Release dry run's packages never reach a release: its run and its
# artifacts are named apart, and language-packages.yml skips dry runs and
# verifies the provenance of what it attaches. A release builds the
# translation engine afresh (the cache only for dry runs), and the RPM build
# takes a prebuilt helper only from the zig route. The translation
# workflows read the repository only and take no input into a shell script
# unquoted. Read as text (no YAML library in the checks' image):
# test-release-workflows.py SOURCE_DIR
import pathlib
import re
import sys
import unittest

SOURCE = pathlib.Path(sys.argv.pop(1))
RELEASE = (SOURCE / ".github/workflows/release.yml").read_text(encoding="utf-8")
PACKAGES = (SOURCE / ".github/workflows/language-packages.yml").read_text(encoding="utf-8")
ENGINE = (SOURCE / ".github/workflows/translate-engine.yml").read_text(encoding="utf-8")
BUILD_RPM = (SOURCE / "ci/build-rpm.sh").read_text(encoding="utf-8")
TRANSLATE = {name: (SOURCE / ".github/workflows" / name).read_text(encoding="utf-8")
             for name in ("translate-scheduled.yml", "translate-catalog.yml", "translate-engine.yml")}
DRY = "${{ inputs.dry_run && 'dry-run-' || '' }}"


class Release(unittest.TestCase):
    def test_run_name_marks_dry_runs(self):
        self.assertRegex(RELEASE, r"(?m)^run-name: \$\{\{ inputs\.dry_run && 'Release \(dry run\)' \|\| 'Release' \}\}$")

    def test_package_artifacts_named_apart(self):
        uploads = re.findall(r"(?m)^\s+name: (.*rpm-.*)$", RELEASE)
        self.assertEqual(uploads, [DRY + "rpm-${{ matrix.arch }}"])
        downloads = re.findall(r"(?m)^\s+pattern: (.*)$", RELEASE)
        self.assertEqual(downloads, [DRY + "rpm-*"])

    def test_dry_run_skips_signing_and_drafting(self):
        for step in ("Sign the packages' build provenance", "Create release"):
            m = re.search(r"- name: " + re.escape(step) + r"\n\s+if: (.*)", RELEASE)
            self.assertIsNotNone(m, step)
            self.assertEqual(m.group(1), "${{ !inputs.dry_run }}", step)


class LanguagePackages(unittest.TestCase):
    def test_skips_dry_runs(self):
        self.assertIn('select(.displayTitle == "Release")', PACKAGES)
        self.assertIn("--name rpm-aarch64", PACKAGES)

    def test_verifies_before_attaching(self):
        verify = PACKAGES.find("gh attestation verify")
        attach = PACKAGES.find("ci/language-packages.sh attach")
        self.assertGreater(verify, 0)
        self.assertGreater(attach, verify)
        self.assertIn('--signer-workflow "$GITHUB_REPOSITORY/.github/workflows/release.yml"', PACKAGES)
        self.assertRegex(PACKAGES, r"(?m)^\s+attestations: read")


class Engine(unittest.TestCase):
    def test_release_uses_cache_only_in_dry_runs(self):
        self.assertEqual(re.findall(r"(?m)^\s+use_cache: (.*)$", RELEASE), ["${{ inputs.dry_run }}"])
        self.assertRegex(RELEASE, r"(?m)^\s+uses: \./\.github/workflows/translate-engine\.yml$")

    def test_use_cache_defaults_off(self):
        for m in re.finditer(r"(?m)^      use_cache:\n        type: boolean\n        default: (\w+)$", ENGINE):
            self.assertEqual(m.group(1), "false")
        self.assertEqual(len(re.findall(r"(?m)^      use_cache:$", ENGINE)), 2)

    def test_cache_restore_and_save_gated(self):
        steps = re.findall(r"(?m)^\s+uses: (actions/cache\S*)$", ENGINE)
        self.assertEqual(sorted(steps), ["actions/cache/restore@v6", "actions/cache/save@v6"])
        for step in ("Restore the built engine", "Save the built engine"):
            m = re.search(r"- name: " + re.escape(step) + r"\n(?:\s+id: \w+\n)?\s+if: (.*)", ENGINE)
            self.assertIsNotNone(m, step)
            self.assertTrue(m.group(1).startswith("inputs.use_cache"), step)

    def test_prebuilt_helper_needs_zig(self):
        self.assertIn('[ -e translate/prebuilt/bin/parrotfish-translate ] && [ "${TRANSLATE_METHOD:-sdk}" != zig ]', BUILD_RPM)
        self.assertRegex(RELEASE, r"(?m)^\s+TRANSLATE_METHOD: \$\{\{ inputs\.engine_method \|\| 'sdk' \}\}$")


def run_scripts(workflow):
    """The text of every run: step, one line or a block."""
    scripts = []
    lines = workflow.split("\n")
    i = 0
    while i < len(lines):
        m = re.match(r"^(\s*)(?:- )?run: ?(.*)$", lines[i])
        i += 1
        if not m:
            continue
        indent = len(m.group(1))
        if m.group(2) not in ("|", ">", "|-", ">-"):
            scripts.append(m.group(2))
            continue
        block = []
        while i < len(lines) and (not lines[i].strip() or len(lines[i]) - len(lines[i].lstrip()) > indent):
            block.append(lines[i])
            i += 1
        scripts.append("\n".join(block))
    return scripts


class TranslateWorkflows(unittest.TestCase):
    def test_read_only_token(self):
        for name in ("translate-scheduled.yml", "translate-catalog.yml", "translate-engine.yml"):
            self.assertRegex(TRANSLATE[name], r"(?m)^permissions:\n  contents: read\n", name)

    def test_no_expression_in_scripts(self):
        for name, workflow in TRANSLATE.items():
            scripts = run_scripts(workflow)
            self.assertTrue(scripts, name)
            for script in scripts:
                self.assertNotIn("${{", script, name)


if __name__ == "__main__":
    unittest.main()
