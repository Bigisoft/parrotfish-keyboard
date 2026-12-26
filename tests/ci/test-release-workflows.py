#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# A Release dry run's packages never reach a release: its run and its
# artifacts are named apart, and language-packages.yml skips dry runs and
# verifies the provenance of what it attaches. Read as text (no YAML library
# in the checks' image):
# test-release-workflows.py SOURCE_DIR
import pathlib
import re
import sys
import unittest

SOURCE = pathlib.Path(sys.argv.pop(1))
RELEASE = (SOURCE / ".github/workflows/release.yml").read_text(encoding="utf-8")
PACKAGES = (SOURCE / ".github/workflows/language-packages.yml").read_text(encoding="utf-8")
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


if __name__ == "__main__":
    unittest.main()
