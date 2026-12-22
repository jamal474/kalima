#!/usr/bin/env python3
"""Write the SideStore/AltStore source (source.json) for one release.

Usage: python3 scripts/make-source.py build/Kalima.ipa v2.2.0 build/source.json

The release workflow uploads the result next to the IPA, so
https://github.com/<repo>/releases/latest/download/source.json always describes
the newest version. Format: https://faq.altstore.io/developers/make-a-source
"""
import datetime
import json
import os
import plistlib
import re
import sys
import zipfile

REPO = os.environ.get("GITHUB_REPOSITORY", "jamal474/Kalima")


def release_notes(version: str) -> str:
    """The changelog section for this version, without markdown marks."""
    with open(os.path.join(os.path.dirname(__file__), "..", "docs", "CHANGELOG.md"), encoding="utf-8") as f:
        text = f.read()
    match = re.search(rf"^## v{re.escape(version)}\b[^\n]*\n(.*?)(?=^## |\Z)", text, re.S | re.M)
    if not match:
        sys.exit(f"error: docs/CHANGELOG.md has no section for v{version}")
    return re.sub(r"\*\*|`", "", match.group(1)).strip()


def main() -> None:
    ipa, tag, output = sys.argv[1:4]
    with zipfile.ZipFile(ipa) as z:
        info = plistlib.loads(z.read("Payload/Kalima.app/Info.plist"))
    version = info["CFBundleShortVersionString"]
    if tag != f"v{version}":
        sys.exit(f"error: tag {tag} doesn't match MARKETING_VERSION {version} in Config/Kalima.xcconfig")

    download = f"https://github.com/{REPO}/releases/download/{tag}"
    source = {
        "name": "kalima",
        "subtitle": "GRE vocabulary that stays with you",
        "website": f"https://github.com/{REPO}",
        "iconURL": f"{download}/icon.png",
        "tintColor": "6290C3",
        "apps": [{
            "name": "kalima",
            "bundleIdentifier": info["CFBundleIdentifier"],
            "developerName": "Md Shabbir Jamal",
            "subtitle": "GRE words, roots and spaced review",
            "localizedDescription": (
                "Learn GRE vocabulary with root words, mnemonics and FSRS-6 spaced review. "
                "Free and open source. No account needed: your words stay on your device."
            ),
            "iconURL": f"{download}/icon.png",
            "tintColor": "6290C3",
            "category": "other",
            "versions": [{
                "version": version,
                "buildVersion": info["CFBundleVersion"],
                "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                "localizedDescription": release_notes(version),
                "downloadURL": f"{download}/Kalima.ipa",
                "size": os.path.getsize(ipa),
                "minOSVersion": info["MinimumOSVersion"],
            }],
            # Must list exactly what the IPA uses, or AltStore refuses to install it.
            "appPermissions": {
                "entitlements": ["com.apple.security.application-groups"],
                "privacy": {k: v for k, v in info.items() if k.endswith("UsageDescription")},
            },
        }],
        "news": [],
    }
    with open(output, "w", encoding="utf-8") as f:
        json.dump(source, f, indent=2, ensure_ascii=False)
    print(f"Wrote {output} for {version}")


if __name__ == "__main__":
    main()
