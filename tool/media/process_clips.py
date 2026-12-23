#!/usr/bin/env python3
"""Turn the mapped library clips into small app clips + posters.

Usage:
  python3 tool/media/process_clips.py [SOURCE_DIR] [OUT_DIR] [--only id1,id2] [--force]

SOURCE_DIR defaults to ~/HUX-media-source (men/ and girl/ inside).
OUT_DIR    defaults to ~/HUX-media-out (kept outside the repo).

For every entry in tool/media/clip_sources.json writes:
  <id>_m.mp4 / <id>_w.mp4   720 px wide, H.264, no audio, faststart
  <id>_m.jpg / <id>_w.jpg   poster frame
and OUT_DIR/clips.json with sizes, for the next step (bundle vs download).
A side with no clip of its own reuses the other side's clip ("fallback": true).
Needs ffmpeg and ffprobe on PATH (brew install ffmpeg).
"""
import json
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MANIFEST = os.path.join(ROOT, "tool", "media", "clip_sources.json")

WIDTH = 720          # 1920x1080 source -> 720x406
CRF = "30"           # visually clean for a 3D figure on white
FPS = "24"
MAX_SECONDS = "8"    # clips are ~6 s; cap anything longer
POSTER_AT = "1.0"    # seconds into the clip


def run(cmd):
    r = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if r.returncode != 0:
        raise RuntimeError(r.stderr.strip().splitlines()[-1] if r.stderr else "ffmpeg failed")
    return r.stdout


def duration(path):
    out = run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
               "-of", "default=nw=1:nk=1", path])
    return float(out.strip() or 0)


def encode(src, dst_mp4, dst_jpg):
    run(["ffmpeg", "-y", "-v", "error", "-i", src, "-t", MAX_SECONDS, "-an",
         "-vf", f"scale={WIDTH}:-2:flags=lanczos,fps={FPS},format=yuv420p",
         "-c:v", "libx264", "-profile:v", "main", "-preset", "slow", "-crf", CRF,
         "-movflags", "+faststart", dst_mp4])
    run(["ffmpeg", "-y", "-v", "error", "-ss", POSTER_AT, "-i", src, "-frames:v", "1",
         "-vf", f"scale={WIDTH}:-2:flags=lanczos", "-q:v", "4", dst_jpg])


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    only = None
    if "--only" in sys.argv:
        only = set(sys.argv[sys.argv.index("--only") + 1].split(","))
        args = [a for a in args if a != sys.argv[sys.argv.index("--only") + 1]]
    force = "--force" in sys.argv
    src_dir = os.path.expanduser(args[0] if len(args) > 0 else "~/HUX-media-source")
    out_dir = os.path.expanduser(args[1] if len(args) > 1 else "~/HUX-media-out")

    for tool in ("ffmpeg", "ffprobe"):
        if not shutil.which(tool):
            sys.exit(f"{tool} not found. Install with: brew install ffmpeg")
    if os.path.abspath(out_dir).startswith(ROOT):
        sys.exit("OUT_DIR must be outside the repo (raw output is not committed).")
    os.makedirs(out_dir, exist_ok=True)

    with open(MANIFEST, encoding="utf-8") as f:
        clips = json.load(f)["clips"]

    result, failed = [], []
    for c in clips:
        if only and c["id"] not in only:
            continue
        entry = {"id": c["id"], "kind": c["kind"], "match": c["match"]}
        for side, base, suffix, other, other_base in (
            ("man", "men", "m", "woman", "girl"),
            ("woman", "girl", "w", "man", "men"),
        ):
            rel, root, fallback = c.get(side), base, False
            if not rel and c.get(other):
                rel, root, fallback = c[other], other_base, True
            if not rel:
                continue
            src = os.path.join(src_dir, root, rel)
            mp4 = os.path.join(out_dir, f"{c['id']}_{suffix}.mp4")
            jpg = os.path.join(out_dir, f"{c['id']}_{suffix}.jpg")
            try:
                if force or not (os.path.isfile(mp4) and os.path.isfile(jpg)):
                    encode(src, mp4, jpg)
                entry[side] = {
                    "video": os.path.basename(mp4),
                    "poster": os.path.basename(jpg),
                    "bytes": os.path.getsize(mp4),
                    "seconds": round(duration(mp4), 2),
                    "fallback": fallback,
                }
            except Exception as e:  # keep going, report at the end
                failed.append(f"{c['id']} {side}: {e}")
        result.append(entry)
        print(".", end="", flush=True)
    print()

    with open(os.path.join(out_dir, "clips.json"), "w", encoding="utf-8") as f:
        json.dump({"version": 1, "clips": result}, f, indent=1)

    sizes = [s["bytes"] for e in result for k in ("man", "woman") if (s := e.get(k))]
    if sizes:
        print(f"{len(sizes)} clips, total {sum(sizes)/1e6:.1f} MB, "
              f"avg {sum(sizes)/len(sizes)/1e3:.0f} KB, max {max(sizes)/1e3:.0f} KB")
    for line in failed:
        print("FAILED", line)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
