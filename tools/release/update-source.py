"""Adds a release to altstore-source.json (the AltStore / SideStore source of Lo-Bit).

Usage: python tools/release/update-source.py <version> <ipa-path> <download-url> [notes-file]
Run by .github/workflows/release.yml after the .ipa is attached to the GitHub Release.
The newest version goes first; a version that is already listed is replaced.
"""
import datetime
import json
import os
import sys

SOURCE = "altstore-source.json"
RAW = "https://raw.githubusercontent.com/sbaurizio/lo-bit/main"


def base_source():
    return {
        "name": "Lo-Bit",
        "identifier": "io.github.sbaurizio.lobit.source",
        "subtitle": "Pixel-art music client for Navidrome",
        "sourceURL": f"{RAW}/{SOURCE}",
        "website": "https://github.com/sbaurizio/lo-bit",
        "iconURL": f"{RAW}/LoBit/Assets.xcassets/AppIcon.appiconset/lobit-icon-256.png",
        "tintColor": "#FFB347",
        "apps": [
            {
                "name": "Lo-Bit",
                "bundleIdentifier": "com.sbaurizio.lobit",
                "developerName": "sbaurizio",
                "subtitle": "Pixel-art client for Navidrome / Subsonic",
                "localizedDescription": (
                    "Lo-Bit streams your self-hosted Navidrome, Subsonic or OpenSubsonic library "
                    "with an interface drawn entirely in pixel art: bitmap fonts, pixelated covers, "
                    "animated pilots and themes you can swap or import. Offline downloads, lyrics, "
                    "playlists, queue and ListenBrainz. Open source (MPL-2.0), based on Cassette."
                ),
                "iconURL": f"{RAW}/LoBit/Assets.xcassets/AppIcon.appiconset/lobit-icon-256.png",
                "tintColor": "#FFB347",
                "category": "entertainment",
                "screenshots": [],
                "versions": [],
                "appPermissions": {"entitlements": [], "privacy": {}},
            }
        ],
        "news": [],
    }


def main():
    version, ipa_path, url = sys.argv[1], sys.argv[2], sys.argv[3]
    notes = f"Lo-Bit {version}."
    if len(sys.argv) > 4 and os.path.exists(sys.argv[4]):
        text = open(sys.argv[4], encoding="utf-8").read().strip()
        if text:
            notes = text
    source = json.load(open(SOURCE, encoding="utf-8")) if os.path.exists(SOURCE) else base_source()
    app = source["apps"][0]
    entry = {
        "version": version,
        "buildVersion": "1",
        "date": datetime.date.today().isoformat(),
        "localizedDescription": notes,
        "downloadURL": url,
        "size": os.path.getsize(ipa_path),
        "minOSVersion": "18.0",
    }
    app["versions"] = [entry] + [v for v in app["versions"] if v.get("version") != version]
    with open(SOURCE, "w", encoding="utf-8", newline="\n") as f:
        json.dump(source, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print(f"{SOURCE}: {version} -> {url} ({entry['size']} bytes)")


if __name__ == "__main__":
    main()
