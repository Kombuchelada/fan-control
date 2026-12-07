#!/usr/bin/env python3
"""Adds a release to a Sparkle appcast, or replaces the entry for that version.

scripts/update-appcast.sh runs this once it has signed the release's zip; see there.
"""

import argparse
import email.utils
import os
import re
import sys
import xml.etree.ElementTree as ET

SPARKLE_NS = "http://www.andymatuschak.org/xml-namespaces/sparkle"
SPARKLE = "{%s}" % SPARKLE_NS


def release_notes(changelog, version):
    """The body of the version's section of a Keep a Changelog file, as Markdown, or None."""
    try:
        with open(changelog, encoding="utf-8") as f:
            lines = f.read().splitlines()
    except FileNotFoundError:
        return None
    heading = re.compile(r"^## \[?%s\]?(\s|$)" % re.escape(version))
    section = None
    for line in lines:
        if section is None:
            if heading.match(line):
                section = []
        elif line.startswith("## "):
            break
        # The link definitions that end the file belong to the headings, not the notes.
        elif not re.match(r"^\[[^\]]+\]:\s", line):
            section.append(line)
    notes = "\n".join(section or []).strip()
    return notes or None


def three_part(version):
    """Sparkle wants minimum system versions as major.minor.patch."""
    parts = version.split(".")
    return ".".join(parts + ["0"] * (3 - len(parts)))


def load_feed(path):
    if os.path.exists(path):
        parser = ET.XMLParser(target=ET.TreeBuilder(insert_comments=True))
        return ET.parse(path, parser)
    rss = ET.Element("rss", {"version": "2.0"})
    channel = ET.SubElement(rss, "channel")
    ET.SubElement(channel, "title").text = "Fan Control"
    ET.SubElement(channel, "language").text = "en"
    return ET.ElementTree(rss)


def make_item(args, notes):
    item = ET.Element("item")
    ET.SubElement(item, "title").text = "Version %s" % args.version
    ET.SubElement(item, "pubDate").text = email.utils.formatdate(usegmt=True)
    ET.SubElement(item, SPARKLE + "version").text = args.build
    ET.SubElement(item, SPARKLE + "shortVersionString").text = args.version
    ET.SubElement(item, SPARKLE + "minimumSystemVersion").text = three_part(args.minimum_system_version)
    if notes:
        # Sparkle 2.9 and later show Markdown notes on macOS 12 and later.
        description = ET.SubElement(item, "description", {SPARKLE + "format": "markdown"})
        description.text = "\n" + notes + "\n"
    ET.SubElement(
        item,
        "enclosure",
        {
            "url": args.url,
            "length": args.length,
            "type": "application/octet-stream",
            SPARKLE + "edSignature": args.signature,
        },
    )
    return item


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("appcast")
    parser.add_argument("--version", required=True, help="CFBundleShortVersionString")
    parser.add_argument("--build", required=True, help="CFBundleVersion")
    parser.add_argument("--minimum-system-version", required=True, help="LSMinimumSystemVersion")
    parser.add_argument("--url", required=True)
    parser.add_argument("--length", required=True)
    parser.add_argument("--signature", required=True, help="sign_update's EdDSA signature")
    parser.add_argument("--changelog", required=True)
    args = parser.parse_args()

    ET.register_namespace("sparkle", SPARKLE_NS)
    ET.register_namespace("dc", "http://purl.org/dc/elements/1.1/")
    tree = load_feed(args.appcast)
    channel = tree.getroot().find("channel")
    items = channel.findall("item")

    # Sparkle compares build numbers (CFBundleVersion): a release that reuses another's is
    # never offered to the Macs that have that other release.
    for other in items:
        other_version = other.findtext(SPARKLE + "shortVersionString")
        if other_version != args.version and other.findtext(SPARKLE + "version") == args.build:
            sys.exit(
                "Version %s already uses build %s. Raise CFBundleVersion in Resources/Info.plist "
                "and build the release again." % (other_version, args.build)
            )

    item = make_item(args, release_notes(args.changelog, args.version))
    same = [other for other in items if other.findtext(SPARKLE + "shortVersionString") == args.version]
    if same:
        position = list(channel).index(same[0])
        for other in same:
            channel.remove(other)
    elif items:
        position = list(channel).index(items[0])
    else:
        position = len(channel)
    channel.insert(position, item)

    ET.indent(tree, "    ")
    tree.write(args.appcast, encoding="utf-8", xml_declaration=True)
    with open(args.appcast, "a", encoding="utf-8") as f:
        f.write("\n")


if __name__ == "__main__":
    main()
