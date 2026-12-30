#!/usr/bin/env python3
"""Build signed per-architecture Sparkle feeds from the packaged ZIPs."""
import argparse
import html
import plistlib
import re
import subprocess
from datetime import datetime, timezone
from email.utils import format_datetime
from pathlib import Path
from xml.etree import ElementTree as ET

BUNDLE_ID = "com.ardenbuilder.kairos"
RELEASES = "https://github.com/JohnVIP/Kairos/releases"
SPARKLE = "http://www.andymatuschak.org/xml-namespaces/sparkle"
ET.register_namespace("sparkle", SPARKLE)


def sparkle(name):
    return f"{{{SPARKLE}}}{name}"


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def write_feeds(folder, tools, notes):
    signer = tools / "sign_update"
    generator = tools / "generate_keys"
    public_key = output(generator, "--account", BUNDLE_ID, "-p")
    if not re.fullmatch(r"[A-Za-z0-9+/]{43}=", public_key):
        raise SystemExit("Kairos signing public key is unavailable.")

    for arch in ("arm64", "x86_64"):
        app = folder / arch / "Build" / "Products" / "Release" / "Kairos.app"
        with (app / "Contents/Info.plist").open("rb") as file:
            info = plistlib.load(file)
        version = info["CFBundleShortVersionString"]
        build = info["CFBundleVersion"]
        if info["CFBundleIdentifier"] != BUNDLE_ID or info.get("SUPublicEDKey") != public_key:
            raise SystemExit(f"{arch}: Built app and Keychain signing key do not match.")
        archive = folder / f"Kairos-{version}-macos-{arch}.zip"
        signature = output(signer, "--account", BUNDLE_ID, "-p", archive)
        if not re.fullmatch(r"[A-Za-z0-9+/]{86}==", signature):
            raise SystemExit(f"{arch}: Invalid signature output.")

        root = ET.Element("rss", version="2.0")
        channel = ET.SubElement(root, "channel")
        ET.SubElement(channel, "title").text = "Kairos"
        ET.SubElement(channel, "link").text = RELEASES
        ET.SubElement(channel, "description").text = "Kairos updates"
        ET.SubElement(channel, sparkle("bundleIdentifier")).text = BUNDLE_ID
        item = ET.SubElement(channel, "item")
        ET.SubElement(item, "title").text = f"Kairos v{version}"
        ET.SubElement(item, sparkle("version")).text = build
        ET.SubElement(item, sparkle("shortVersionString")).text = version
        ET.SubElement(item, sparkle("minimumSystemVersion")).text = info["LSMinimumSystemVersion"]
        ET.SubElement(item, "pubDate").text = format_datetime(datetime.now(timezone.utc))
        release_url = f"{RELEASES}/tag/v{version}"
        ET.SubElement(item, "link").text = release_url
        ET.SubElement(item, "description").text = (
            f'<pre style="white-space: pre-wrap; font: inherit">{html.escape(notes)}</pre>'
            f'<p><a href="{release_url}">发行记录 / Release on GitHub</a></p>'
        )
        ET.SubElement(item, "enclosure", {
            "url": f"{RELEASES}/download/v{version}/{archive.name}",
            "length": str(archive.stat().st_size),
            "type": "application/zip",
            sparkle("edSignature"): signature,
        })
        feed = folder / f"appcast-{arch}.xml"
        ET.indent(root)
        ET.ElementTree(root).write(feed, encoding="utf-8", xml_declaration=True)
        subprocess.run([signer, "--account", BUNDLE_ID, feed], check=True)
        subprocess.run([signer, "--account", BUNDLE_ID, "--verify", feed], check=True)
        print(feed)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build", type=Path, required=True, help="Output directory from scripts/package.sh")
    parser.add_argument("--sparkle-tools", type=Path, required=True, help="Sparkle distribution's bin directory")
    parser.add_argument("--release-notes", type=Path, required=True, help="Chinese and English release notes")
    args = parser.parse_args()
    write_feeds(args.build.resolve(), args.sparkle_tools.resolve(), args.release_notes.read_text(encoding="utf-8"))
