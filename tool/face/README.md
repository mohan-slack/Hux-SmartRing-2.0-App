# GNM face bench (Phase 0)

Dev-only tools for the "GNM face plan" (plan doc). Nothing here ships in
the app until a later phase copies a reviewed asset into `assets/`.

Rules
- GNM lives OUTSIDE the repo (`~/HUX-gnm`), in its own Python 3.12 env.
- Bench photos/videos of real people live in `~/HUX-bench-originals/face/`
  (adults, written consent). Never in the repo, never uploaded.
- Script output goes to `~/HUX-gnm-out/` (outside the repo).
- Store numbers, not faces: no identity values, landmarks or meshes of a
  real person are kept after a bench run.
- GNM is Apache 2.0 (code and weights). Keep the NOTICE and citation.

One-time setup (Mac)
```
brew install llvm ffmpeg
python3.12 -m venv ~/HUX-gnm/.venv
source ~/HUX-gnm/.venv/bin/activate
git clone https://github.com/google/gnm.git ~/HUX-gnm/gnm
cd ~/HUX-gnm/gnm && git rev-parse HEAD > ~/HUX-gnm/PINNED_COMMIT
pip install -e ".[predict-all]" trimesh fast-simplification
export DRJIT_LIBLLVM_PATH="$(brew --prefix llvm)/lib/libLLVM.dylib"
```

Step 1 - export assets (downloads GNM Head + the small landmark model once)
```
source ~/HUX-gnm/.venv/bin/activate
python tool/face/export_gnm_assets.py            # writes ~/HUX-gnm-out/
```

Step 2 - landmark bench on the Mac (CPU time, uncertainty)
```
python tool/face/bench_glr.py ~/HUX-bench-originals/face/   # folder of .jpg/.png
```
