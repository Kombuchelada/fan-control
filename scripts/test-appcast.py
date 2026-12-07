#!/usr/bin/env python3
"""Checks scripts/update-appcast.sh: the entry it writes for a release, where the release notes
come from, and replacing an entry. scripts/test.sh runs it.

Each test runs the real script in a scratch copy of the repository (its scripts, a CHANGELOG.md
when the test wants one, and a link to this checkout's .build for Sparkle's sign_update), on zips
holding a stand-in app, signed with a throwaway key.
"""

import base64
import email.utils
import os
import plistlib
import shutil
import subprocess
import tempfile
import time
import unittest
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SPARKLE = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"

CHANGELOG = """\
# Changelog

All notable changes to Fan Control are listed here.

## [Unreleased]

### Added

- Something not released yet.

## [1.3.0] - 2026-12-20

### Fixed

- Fans **stuck** at minimum, see [#12](https://github.com/example/issues/12).

## [1.2.0] - 2026-12-06

### Added

- `fanctl watch` logs fan state.

[Unreleased]: https://github.com/Kombuchelada/fan-control/compare/v1.3.0...HEAD
[1.3.0]: https://github.com/Kombuchelada/fan-control/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/Kombuchelada/fan-control/releases/tag/v1.2.0
"""


class UpdateAppcastTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # Fetches Sparkle into this checkout's .build if it isn't there yet: the scratch copies
        # have no Package.swift to fetch it with.
        result = subprocess.run(
            [os.path.join(ROOT, "scripts", "sparkle.sh"), "sign_update", "--help"],
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            raise RuntimeError("Couldn't get Sparkle's sign_update:\n" + result.stdout + result.stderr)

    def setUp(self):
        self.repo = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.repo)
        os.mkdir(os.path.join(self.repo, "scripts"))
        for name in ("update-appcast.sh", "appcast.py", "release.env", "sparkle.sh"):
            shutil.copy2(os.path.join(ROOT, "scripts", name), os.path.join(self.repo, "scripts"))
        os.symlink(os.path.join(ROOT, ".build"), os.path.join(self.repo, ".build"))
        self.key = os.path.join(self.repo, "throwaway.key")
        with open(self.key, "w") as f:
            f.write(base64.b64encode(os.urandom(32)).decode())
        self.feed = os.path.join(self.repo, "site", "appcast.xml")

    def write_changelog(self):
        with open(os.path.join(self.repo, "CHANGELOG.md"), "w") as f:
            f.write(CHANGELOG)

    def make_zip(self, version, build, padding=0):
        """A zip of a stand-in Fan Control.app, as scripts/package.sh would publish it. A build
        of None leaves CFBundleVersion out."""
        staging = tempfile.mkdtemp(dir=self.repo)
        contents = os.path.join(staging, "Fan Control.app", "Contents")
        os.makedirs(contents)
        info = {"CFBundleShortVersionString": version, "LSMinimumSystemVersion": "14.0"}
        if build is not None:
            info["CFBundleVersion"] = build
        with open(os.path.join(contents, "Info.plist"), "wb") as f:
            plistlib.dump(info, f)
        with open(os.path.join(contents, "padding"), "wb") as f:
            f.write(os.urandom(padding))
        archive = os.path.join(staging, "Fan-Control.zip")
        subprocess.run(
            ["ditto", "-c", "-k", "--keepParent", os.path.join(staging, "Fan Control.app"), archive],
            check=True,
        )
        return archive

    def run_script(self, version, archive, env=None):
        return subprocess.run(
            [os.path.join(self.repo, "scripts", "update-appcast.sh"), version,
             "--archive", archive, "--ed-key-file", self.key],
            env={**os.environ, **(env or {})},
            capture_output=True,
            text=True,
        )

    def publish(self, version, archive, env=None):
        result = self.run_script(version, archive, env)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def items(self):
        channel = ET.parse(self.feed).getroot().find("channel")
        return {item.findtext(SPARKLE + "shortVersionString"): item for item in channel.findall("item")}

    def item_versions(self):
        channel = ET.parse(self.feed).getroot().find("channel")
        return [item.findtext(SPARKLE + "shortVersionString") for item in channel.findall("item")]

    def assert_verifies(self, signature, archive):
        result = subprocess.run(
            [os.path.join(ROOT, "scripts", "sparkle.sh"), "sign_update", "--verify",
             "--ed-key-file", self.key, archive, signature],
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_creates_the_feed_with_a_signed_entry_for_the_release(self):
        archive = self.make_zip("1.2.0", "6")

        before = time.time()
        self.publish("1.2.0", archive)
        after = time.time()

        item = self.items()["1.2.0"]
        self.assertEqual(item.findtext(SPARKLE + "version"), "6")
        self.assertEqual(item.findtext(SPARKLE + "minimumSystemVersion"), "14.0.0")
        published = email.utils.parsedate_to_datetime(item.findtext("pubDate")).timestamp()
        # pubDate has whole seconds.
        self.assertTrue(before - 1 <= published <= after + 1, (before, published, after))
        enclosure = item.find("enclosure")
        self.assertEqual(
            enclosure.get("url"),
            "https://github.com/Kombuchelada/fan-control/releases/download/v1.2.0/Fan-Control.zip",
        )
        self.assertEqual(enclosure.get("length"), str(os.path.getsize(archive)))
        self.assertEqual(enclosure.get("type"), "application/octet-stream")
        self.assert_verifies(enclosure.get(SPARKLE + "edSignature"), archive)
        # No CHANGELOG.md: no release notes.
        self.assertIsNone(item.find("description"))

    def test_release_notes_are_the_versions_changelog_section(self):
        self.write_changelog()

        self.publish("1.3.0", self.make_zip("1.3.0", "7"))
        self.publish("1.2.0", self.make_zip("1.2.0", "6"))
        self.publish("1.4.0", self.make_zip("1.4.0", "8"))

        items = self.items()
        self.assert_notes(
            items["1.3.0"],
            "### Fixed\n\n- Fans **stuck** at minimum, see [#12](https://github.com/example/issues/12).",
        )
        # The last section stops before the link definitions at the end of the file.
        self.assert_notes(items["1.2.0"], "### Added\n\n- `fanctl watch` logs fan state.")
        # No section for the version: no notes.
        self.assertIsNone(items["1.4.0"].find("description"))

    def assert_notes(self, item, markdown):
        description = item.find("description")
        self.assertEqual(description.get(SPARKLE + "format"), "markdown")
        self.assertEqual(description.text.strip(), markdown)

    def test_republishing_a_version_replaces_its_entry(self):
        self.publish("1.2.0", self.make_zip("1.2.0", "6"))
        self.publish("1.3.0", self.make_zip("1.3.0", "7"))
        before = ET.tostring(self.items()["1.3.0"])
        rebuilt = self.make_zip("1.2.0", "6", padding=1000)

        self.publish("1.2.0", rebuilt, env={"REPO": "someone/renamed"})

        # Sparkle ignores the order. New entries go first and a replaced one stays where it was,
        # so a diff of site/appcast.xml shows only the release that changed.
        self.assertEqual(self.item_versions(), ["1.3.0", "1.2.0"])
        enclosure = self.items()["1.2.0"].find("enclosure")
        self.assertEqual(enclosure.get("length"), str(os.path.getsize(rebuilt)))
        self.assertEqual(
            enclosure.get("url"),
            "https://github.com/someone/renamed/releases/download/v1.2.0/Fan-Control.zip",
        )
        self.assertEqual(ET.tostring(self.items()["1.3.0"]), before)

    def test_refuses_an_archive_sparkle_could_not_offer(self):
        self.publish("1.2.0", self.make_zip("1.2.0", "6"))
        with open(self.feed, "rb") as f:
            feed = f.read()

        for version, archive, reason in [
            ("1.3.0", self.make_zip("1.2.1", "7"), "is version 1.2.1, not 1.3.0"),
            ("1.3.0", self.make_zip("1.3.0", "6"), "build 6"),
            ("1.3.0", self.make_zip("1.3.0", None), "no CFBundleVersion"),
        ]:
            with self.subTest(reason):
                result = self.run_script(version, archive)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(reason, result.stderr)
                with open(self.feed, "rb") as f:
                    self.assertEqual(f.read(), feed)


if __name__ == "__main__":
    unittest.main()
