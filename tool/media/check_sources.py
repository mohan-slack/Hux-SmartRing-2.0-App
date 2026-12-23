#!/usr/bin/env python3
"""Check tool/media/clip_sources.json against the local clip source folder.

Usage:  python3 tool/media/check_sources.py [SOURCE_DIR]
SOURCE_DIR defaults to ~/HUX-media-source and must hold the clean
(no watermark) library as  men/<folder>/<clip>.mp4  and  girl/<folder>/<clip>.mp4.

Reads only file names. Prints nothing from the clips themselves.
Exit code 1 if any mapped clip is missing or a path looks like the
watermarked reel set (numbered folders).
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MANIFEST = os.path.join(ROOT, "tool", "media", "clip_sources.json")


def main() -> int:
    src = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/HUX-media-source")
    with open(MANIFEST, encoding="utf-8") as f:
        clips = json.load(f)["clips"]

    problems = []
    for c in clips:
        for side, base in (("man", "men"), ("woman", "girl")):
            rel = c.get(side)
            if not rel:
                continue
            if re.match(r"^\d+", rel.split("/")[0]):
                problems.append(f"{c['id']}: {side} path is in a numbered reel folder (watermarked set)")
            path = os.path.join(src, base, rel)
            if os.path.isdir(src) and not os.path.isfile(path):
                problems.append(f"{c['id']}: missing {base}/{rel}")

    exact = sum(c["match"] == "exact" for c in clips)
    close = sum(c["match"] == "close" for c in clips)
    none = sum(c["match"] == "none" for c in clips)
    print(f"{len(clips)} entries: {exact} exact, {close} close, {none} without a clip")
    if not os.path.isdir(src):
        print(f"Source folder not found: {src} (checked manifest only)")
    for p in problems:
        print("PROBLEM", p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
