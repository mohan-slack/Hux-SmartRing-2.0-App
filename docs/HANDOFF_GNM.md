# Handoff: GNM face work + open items (23 Dec 2026)

Continuation notes from the Cowork session, for Claude Code. Read with CLAUDE.md.

## Working style
- Go one step at a time. Claude edits code; Mohan runs `flutter analyze`, tests and
  builds, then pastes output. "next" / "passed" = continue.
- Replies terse. Code, commits, security notes written normally.
- Flutter 3.50 / Dart 3.14. Package `hux_app`. Most files import
  `package:material_ui/material_ui.dart`, not flutter/material.

## Immediate next step
1. Fix just applied: `lib/core/face/face_ratios.dart` line 68 split
   (`double x(int i) => ...; double y(int i) => ...;`). Rerun:
   ```
   flutter analyze
   flutter test test/face/ test/vault/
   ```
   Fix whatever remains in the new accuracy-recorder code (below).
2. Mohan: real-iPhone test of GNM check-ins (download card, debug ms line,
   "Relax your face" and turn hints, results).
3. 2-week accuracy sessions (debug screen), then analyse exported CSV:
   day-to-day spread and agreement with iPhone Face check mm. Go/no-go for an
   Android Face check estimate (Phase 4).

## GNM (Google, Apache 2.0, commit 2852a9917f9e50d3a92c683c710119e34c30dd26)
- GLR edge_xxs landmark model (33,359,088 bytes, sha256 3bc19356...cb174) hosted in
  public Supabase bucket `models` at `models/glr_head_small_v4_0/model.tflite`.
  Downloaded on demand, SHA-checked (`lib/core/face/glr_model_store.dart`).
  Input [1,448,448,3] uint8; outputs 729 points (663 face + 66 tongue) + variances.
  ROI: square box x1.2, same centre, black padding.
- Runtime: flutter_litert ^4.5.0, run off UI thread.
- Fitter (`lib/core/face/gnm_fitter.dart`): scaled orthographic, joint
  Levenberg-Marquardt, priors identity 4 / expression 64, 170 identity + 60
  expression components (`assets/face/gnm_fit_v4.bin`). Head shape fitted once per
  session in an isolate; per frame pose+expression only (6 iterations).
- Accept-frame limits: |yaw| <= 3 deg, |pitch| <= 10 deg, lowerFaceActivity < 2.0,
  relative sigma <= 0.02.
- Bench (facing camera): GLR nose +/-0.22 deg, balance +/-0.27 vs MediaPipe
  +/-0.29, +/-0.52. Relaxed activity 1.2-1.8; smile / puffed cheeks 2.7-3.2.

### Key files
- `lib/core/face/`: face_mesh_asset, glr_model_store, glr_landmarks, glr_engine,
  glr_frames, glr_service (singleton), gnm_fitter, face_ratios (new).
- `lib/screens/face/`: face_head_painter, face_zone_map, accuracy_session_screen (new,
  debug only).
- `lib/screens/vault/live_tracker.dart` (gnm* fields on TrackedFrame),
  `recovery_screen.dart` (GNM for nose line / face balance, `_GnmOffer` download card),
  `lib/core/vault/recovery.dart` (RecoveryEntry.method 'mp'/'gnm').
- `assets/face/`: gnm_head_v4.bin, glr_roles.json, gnm_fit_v4.bin,
  gnm_fit_v4_names.json, NOTICE.txt (also in LicenseRegistry).
- `tool/face/`: export scripts and benches (export_gnm_assets.py, bench_glr.py,
  bench_compare.py, export_fitter_asset.py, bench_fitter.py). Bench output in
  ~/HUX-gnm-out.
- Tests: `test/face/*`, `test/vault/recovery_method_test.dart`.

### Accuracy recorder (just built, not yet passing analyze)
- `face_ratios.dart`: FaceRatioPoints.pick (eye outer corners; cheek band at nose
  tip height; lower-face band at chin + 4.5 cm; upper cheeks vs lower forehead
  eyeY+0.02..0.045), neutral head (identity only), ratios / eye distance.
  AccuracySession JSON (keys at,p,r,sd,n,ic,ij,if) + CSV.
- VaultData.accuracy (json 'acc'), VaultService.addAccuracy / clearAccuracy.
  Encrypted; not included for family members.
- AccuracySessionScreen: participant code, 5 accepted frames, full fit in isolate,
  median + spread, same-day iPhone Face check mm, CSV share.
- app_shell: Me-menu row 'accuracy', kDebugMode only.
- `test/face/face_ratios_test.dart`: 5 tests.

## Rules (must keep)
- Never print secrets/tokens (check lengths only). `.env`, `.env.cli`, `.env.mock`
  gitignored. Load `supabase/.env.cli` with `set -a; source supabase/.env.cli; set +a`,
  never `set -x`; unset after. Commercial keys only as Supabase secrets.
- No deleting files: mistakes go to `_to_delete/` (gitignored).
- Health data stays on phone, encrypted, with consent; never in monitoring.
  No AI on images; no diagnosis. Widgets/notifications: no health numbers beyond Charge.
- Camera frames never recorded, saved or sent. GPS keeps totals only.
- Face/GNM: bench photos of real people only in ~/HUX-bench-originals/face/ (adults,
  consent), never in repo or uploaded. Store numbers only, never identity values,
  landmarks or meshes of real people. No avatars. No health judgement from face
  shape (wellness only; GNM model cards forbid diagnosis and identification).
  Participant codes (P1), never names.
- No decompiling competitors. No AGPL/GPL code. No unlicensed media ("DEMIC"
  reels banned). Repo stays private while assets/clips is committed.
- Krishna speaks only Gita verses. MedGemma never diagnoses. Circles: adults only,
  no health data. bench_data/ gitignored.

## Parked (later)
- Maintenance doc sections, kill-switch, crash reporting, CI (`--linked`, CLI update),
  yoga visuals.
- Earlier 5 parked items; confirm GNM limits with more people.

## Plan docs (Claude Docs, claude.ai)
- Plan: 281f3f80-9528-459e-97d0-1e4e8bcb9915 (tabs "Exercises & media",
  "GNM face plan", status section 7).
- Maintenance: 2e2309df-0334-475c-99a6-a4522a99b43e.
