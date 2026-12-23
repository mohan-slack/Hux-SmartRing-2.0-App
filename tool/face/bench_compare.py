#!/usr/bin/env python3
"""Phase 2 gate: does GNM's small landmark model (GLR) measure HUX's face
check-ins more steadily than MediaPipe, which HUX uses today?

Put 10+ photos taken one after another WITHOUT moving (same pose, face
relaxed, looking at the camera) in ~/HUX-bench-originals/face/still/.
Other photos in ~/HUX-bench-originals/face/ are reported one by one.

Usage: python tool/face/bench_compare.py [~/HUX-bench-originals/face]

For each method it prints nose line (degrees) and face balance (%), and for
the still set the spread (standard deviation). Smaller spread on the still
set = steadier check-ins. Numbers only; nothing is saved.
Needs: pip install mediapipe   (and ~/HUX-gnm-out/landmark_roles.json from
export_gnm_assets.py).
"""
import glob
import json
import math
import os
import statistics
import sys
import urllib.request

import numpy as np

ROOT = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/HUX-bench-originals/face")
MP_MODEL = os.path.expanduser("~/HUX-gnm/face_landmarker.task")
MP_URL = "https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task"

# MediaPipe roles: the same indices as lib/core/vault/mirror_anchors.dart.
MP = dict(forehead=10, chin=152, noseBridge=168, noseTip=4)
MP_PAIRS = [(33, 263), (133, 362), (61, 291), (234, 454), (50, 280), (172, 397)]


def signed_angle(a, b):
    return math.degrees(math.atan2(a[0] * b[1] - a[1] * b[0], a[0] * b[0] + a[1] * b[1]))


def nose_line(lm, r):
    mid = lm[r["chin"]] - lm[r["forehead"]]
    nose = lm[r["noseTip"]] - lm[r["noseBridge"]]
    return signed_angle(mid, nose)


def balance(lm, r, pairs):
    a, b = lm[r["forehead"]], lm[r["chin"]]
    d = b - a
    ln = np.hypot(*d)
    dist = lambda p: abs((p[0] - a[0]) * d[1] - (p[1] - a[1]) * d[0]) / ln
    vals = []
    for i, j in pairs:
        dr, dl = dist(lm[i]), dist(lm[j])
        if dr + dl > 0:
            vals.append(abs(dr - dl) / (dr + dl))
    return 100 * (1 - sum(vals) / len(vals))


def main():
    import mediapy as media
    roles_path = os.path.expanduser("~/HUX-gnm-out/landmark_roles.json")
    if not os.path.exists(roles_path):
        sys.exit("landmark_roles.json not found: run  python tool/face/export_gnm_assets.py  first.")
    roles = json.load(open(roles_path))
    glr_pairs = roles["mirrorPairs"]
    # Inner-face pairs only (both points within 4.5 cm of the midline on the
    # average head): face edges shift most when the head turns a little.
    tmpl = np.load(os.path.expanduser("~/HUX-gnm-out/landmark_bases.npz"))["template"]
    inner_pairs = [p for p in glr_pairs if abs(tmpl[p[0], 0]) < 0.045 and abs(tmpl[p[1], 0]) < 0.045]
    if not os.path.exists(MP_MODEL):
        print("Downloading MediaPipe face landmarker model (once)...")
        urllib.request.urlretrieve(MP_URL, MP_MODEL)
    import mediapipe as mp
    from mediapipe.tasks.python import vision, BaseOptions
    mp_det = vision.FaceLandmarker.create_from_options(
        vision.FaceLandmarkerOptions(base_options=BaseOptions(model_asset_path=MP_MODEL), num_faces=1))
    from gnm.prediction.models import catalog
    from gnm.prediction.predictors import landmarks
    from gnm.prediction.predictors.detectors import iterative_detector
    from gnm.shape import gnm_numpy
    glr = landmarks.LandmarkModel.from_remote(version=gnm_numpy.GNMMajorVersion.V4, variant=gnm_numpy.GNMVariant.HEAD,
                                              preset=catalog.LandmarkModelPreset.EDGE_XXS)
    det = iterative_detector.IterativeDetector(model=glr)

    from PIL import Image, ImageOps

    def load(path):
        # Phone photos often store "rotate 90°" in EXIF instead of rotating
        # the pixels; apply it so every photo is upright.
        with Image.open(path) as im:
            return np.asarray(ImageOps.exif_transpose(im).convert("RGB"), dtype=np.uint8)

    def run(path):
        img = load(path)
        h, w = img.shape[:2]
        out = {}
        res = mp_det.detect(mp.Image(image_format=mp.ImageFormat.SRGB, data=np.ascontiguousarray(img)))
        if res.face_landmarks:
            lm = np.array([[p.x * w, p.y * h] for p in res.face_landmarks[0]])
            out["mediapipe"] = (nose_line(lm, MP), balance(lm, MP, MP_PAIRS))
        boxes = det.predict_from_image(img)
        if boxes:
            lm = np.asarray(glr.predict_from_image(img, roi=glr.roi_from_box(boxes[0])).image_coordinates[0])
            out["glr"] = (nose_line(lm, roles), balance(lm, roles, glr_pairs))
            out["glr_inner"] = (out["glr"][0], balance(lm, roles, inner_pairs))
            # Head turn: nose tip between the face edges, 0.5 = facing the camera.
            span = lm[roles["leftFaceEdge"]][0] - lm[roles["rightFaceEdge"]][0]
            out["turn"] = (lm[roles["noseTip"]][0] - lm[roles["rightFaceEdge"]][0]) / span if span else float("nan")
        return out

    exts = ("*.jpg", "*.jpeg", "*.png", "*.JPG", "*.PNG")
    still = sorted(sum((glob.glob(os.path.join(ROOT, "still", e)) for e in exts), []))
    others = sorted(sum((glob.glob(os.path.join(ROOT, e)) for e in exts), []))
    print(f"GLR mirror pairs used: {len(glr_pairs)}, inner-face only: {len(inner_pairs)} (MediaPipe: {len(MP_PAIRS)})")
    if still:
        rows = [run(p) for p in still]
        for p, r in zip(still, rows):
            cells = "   ".join(f"{m}: {r[m][0]:6.2f}° {r[m][1]:6.2f}%" if m in r else f"{m}: no face" for m in ("mediapipe", "glr", "glr_inner"))
            turn = f"turn {r['turn']:.2f}" if "turn" in r else "          "
            print(f"  {os.path.basename(p)[:16]:16s} {turn}  {cells}")
        print(f"\nStill set ({len(still)} photos, same pose): spread = steadiness, smaller is better")
        for m in ("mediapipe", "glr", "glr_inner"):
            v = [r[m] for r in rows if m in r]
            if len(v) >= 2:
                nl, bal = zip(*v)
                print(f"  {m:10s} nose line {statistics.mean(nl):6.2f}° ± {statistics.stdev(nl):.2f}   "
                      f"balance {statistics.mean(bal):6.2f}% ± {statistics.stdev(bal):.2f}   (faces found {len(v)}/{len(rows)})")
        front = [r for r in rows if "turn" in r and abs(r["turn"] - 0.5) < 0.04]
        print(f"\nFacing the camera only (turn 0.46-0.54): {len(front)} photos")
        for m in ("mediapipe", "glr", "glr_inner"):
            v = [r[m] for r in front if m in r]
            if len(v) >= 2:
                nl, bal = zip(*v)
                print(f"  {m:10s} nose line {statistics.mean(nl):6.2f}° ± {statistics.stdev(nl):.2f}   "
                      f"balance {statistics.mean(bal):6.2f}% ± {statistics.stdev(bal):.2f}")
    else:
        print("\nNo still set: add 10+ same-pose photos to", os.path.join(ROOT, "still"))
    if others:
        print("\nOther photos (nose line °, balance %):")
        for p in others:
            r = run(p)
            cells = "   ".join(f"{m}: {r[m][0]:6.2f}° {r[m][1]:6.2f}%" if m in r else f"{m}: no face" for m in ("mediapipe", "glr", "glr_inner"))
            turn = f"turn {r['turn']:.2f}" if "turn" in r else "          "
            print(f"  {os.path.basename(p)[:16]:16s} {turn}  {cells}")


if __name__ == "__main__":
    main()
