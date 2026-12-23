#!/usr/bin/env python3
"""Phase 0: run the SMALL landmark model (GLR edge_xxs) on a folder of
photos on the Mac and report time per image and landmark uncertainty.

Usage: python tool/face/bench_glr.py ~/HUX-bench-originals/face/ [--overlay]

Prints numbers only. With --overlay, writes overlay images to
~/HUX-gnm-out/overlays/ for a visual check (delete them after).
No landmarks or faces are saved otherwise.
"""
import glob
import os
import statistics
import sys
import time

import numpy as np


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not args:
        sys.exit(__doc__)
    folder = os.path.expanduser(args[0])
    overlay = "--overlay" in sys.argv
    import mediapy as media
    from gnm.prediction.models import catalog
    from gnm.prediction.predictors import landmarks
    from gnm.prediction.predictors.detectors import iterative_detector
    from gnm.shape import gnm_numpy

    model = landmarks.LandmarkModel.from_remote(version=gnm_numpy.GNMMajorVersion.V4, variant=gnm_numpy.GNMVariant.HEAD,
                                                preset=catalog.LandmarkModelPreset.EDGE_XXS)
    detector = iterative_detector.IterativeDetector(model=model)
    files = sorted(sum((glob.glob(os.path.join(folder, e)) for e in ("*.jpg", "*.jpeg", "*.png", "*.JPG", "*.HEIC")), []))
    if not files:
        sys.exit(f"No images in {folder}")
    out_dir = os.path.expanduser("~/HUX-gnm-out/overlays")
    times, sig_med, sig_p90, misses = [], [], [], 0
    for i, path in enumerate(files):
        img = np.asarray(media.read_image(path))[..., :3].astype(np.uint8)
        boxes = detector.predict_from_image(img)
        if not boxes:
            misses += 1
            continue
        roi = model.roi_from_box(boxes[0])
        t = time.perf_counter()
        pred = model.predict_from_image(img, roi=roi)
        times.append((time.perf_counter() - t) * 1000)
        s = np.asarray(pred.image_sigmas[0]).reshape(729, -1).mean(1)
        # As % of face width, so photo resolution doesn't change the number.
        xy = np.asarray(pred.image_coordinates[0])[:663]
        width = float(xy[:, 0].max() - xy[:, 0].min()) or 1.0
        s = s[:663] / width * 100
        sig_med.append(float(np.median(s)))
        sig_p90.append(float(np.percentile(s, 90)))
        print(f"  {os.path.basename(path)}: median {sig_med[-1]:.2f}%, p90 {sig_p90[-1]:.2f}% of face width")
        if overlay:
            from gnm.prediction.fitter.visualization import landmarks as viz
            os.makedirs(out_dir, exist_ok=True)
            media.write_image(os.path.join(out_dir, f"{i:03d}.png"),
                              viz.image_with_landmarks(image=img, coordinates=pred.image_coordinates[0]))
    print(f"images: {len(files)}, no face found: {misses}")
    if times:
        warm = times[1:] or times
        print(f"landmark model time (Mac CPU, after first): median {statistics.median(warm):.0f} ms, max {max(warm):.0f} ms")
        print(f"face-point uncertainty, % of face width (663 points): median of medians {statistics.median(sig_med):.2f}, "
              f"median p90 {statistics.median(sig_p90):.2f}, worst p90 {max(sig_p90):.2f}")
    if overlay:
        print(f"overlays: {out_dir}  (delete after checking)")


if __name__ == "__main__":
    main()
