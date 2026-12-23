# Google GNM and HUX face features — research and plan

Researched 21 Dec 2026 from the GNM repo, both model cards, the GNM Shape README, the project page and the GNM Head technical report (arXiv 2607.23687), then checked against HUX code. Nothing built yet.

## 1. What GNM actually is (checked, not from the video)

- **GNM Head**: a parametric 3D head model learned from high-resolution scans. 17,821 vertices. 253 identity parameters (170 head, 3 eyeball, 80 teeth) and 383 expression parameters (100 per eye region, 150 lower face, 32 tongue, 1 iris), plus 4 joint rotations and a translation. Includes eyeballs, teeth and tongue. Backends: NumPy, JAX, PyTorch, TensorFlow.
- **GNM Prediction** (released 17 Dec 2026), four parts:
  - **GLR landmarks**: 729 dense 2D points (663 face + 66 tongue) with a per-point uncertainty. Two sizes: edge\_xxs \~33 MB TFLite (phone-sized) and vit\_large \~1.6 GB.
  - **GMR mesh regressor**: photo to 3D parameters. \~1.87 GB TFLite only. Reported 3D error 6.00 mm root-aligned, 3.06 mm in neutral pose.
  - **Fitter**: JAX optimiser that refines the 3D fit against the landmarks; can share one identity across many photos or a video.
  - **OpenXR mapper**: \~2.7 MB TFLite turning 383 expression values into 68 standard blendshapes (jaw open, smile, wink...).
- **Licence**: Apache 2.0 for code and model weights; commercial use allowed. Training data consented or synthetic only.
- **Model cards say out of scope**: medical diagnostics, and identification or surveillance.
- **Fairness**: landmark error reported across Monk Skin Tone 1–10 and age groups (edge\_xxs 2.25–2.87 px across skin tones), useful for an Indian user base.
- **Runtime**: Python 3.12+, JAX, Mitsuba, LLVM. The full pipeline is a desktop tool. Only GLR edge\_xxs and the OpenXR mapper are small enough for a phone. Flutter route: flutter\_litert (official successor to tflite\_flutter, Google publisher).
- **Corrections to the video**: it does run “on your own computer”, but the accurate 3D models are 1.6–1.9 GB each; on a phone only the small landmark model is practical.

## 2. What HUX has today

| Feature | How it works now | Platform |
| --- | --- | --- |
| Face check (weekly shape change, mm, colour map) | ARKit TrueDepth 1,220-point face model, two-half repeat check, relaxed-face gate from ARKit blendshapes | iPhone only |
| Face swelling and nose off-centre (Recovery) | Same TrueDepth path (face3d.dart) | iPhone only |
| Nose line, face balance, neck turn (Recovery) | MediaPipe 478-point mesh, 2D, median of tries and best frames | Android + iPhone |
| Health Vault Mirror (live glow on body parts) | MediaPipe face mesh + ML Kit pose, live | Android + iPhone |
| Face zone colour map | Hand-drawn 2D face outline | iPhone |

The gap that matters: most Indian users are on Android, and Face check plus face swelling are iPhone-only because they need the depth camera.

## 3. Where GNM fits (and where it does not)

| Idea | Value for HUX | Fit with HUX rules | Verdict |
| --- | --- | --- | --- |
| A. 3D face for the Face check colour map, using GNM’s average template head (not the user’s face) | Clearer map, same look on both platforms | No user data involved | Do first |
| B. GLR edge\_xxs on the phone for check-in measures (nose line, face balance, neck turn), with per-point uncertainty to drop bad frames | Steadier numbers, fairness data across skin tones | On-device, frames never stored or sent | Do after a bench test beats MediaPipe |
| C. Small on-phone fitter in Dart: fits head pose and expression (and a few identity values) to the 729 landmarks, using only the 729 landmark rows of the model (\~3–6 MB, not the 54 MB full model) | Neutral-face gate on Android; face balance that copes with small head turns | On-device; store only derived numbers, never identity values | Do after B |
| D. Face check on Android as an estimate: scale-free ratios (cheek width / eye distance, jaw width / eye distance) from the fitted shape, averaged over many frames | Android parity for Face check and face swelling | Shown as an estimate with a wider noise band; never “mm” unless validated | Only if the bench (Phase 0) shows week-to-week noise small enough |
| E. Dev-only test bench: synthetic heads from GNM’s identity and expression samplers to test Face check maths (head turn, smile, lighting) | Catches measurement bugs before users do | Synthetic data only, on the Mac | Do in Phase 0 |
| F. Avatars, digital twins, face animation of the user | Not a wellness need | Face identity data is sensitive; out of HUX scope | Not doing |
| G. Uploading photos to a server to run the large models | Better 3D | Breaks “camera frames never sent” | Not doing |
| H. Any health judgement from face shape (illness, age, “puffy” score) | — | Model cards and HUX rules both forbid diagnosis | Not doing |

## 4. Plan

### Phase 0 — Bench on the Mac (go / no-go)

- Install GNM in a separate Python 3.12 env outside the repo (pin the exact commit). Originals stay outside the repo like \~/HUX-bench-originals.
- Export three dev assets with a script in tool/face/: a decimated template head mesh (\~3–5k triangles) with zone labels; the 729 landmark rows of the identity and expression bases (fp16); the GLR edge\_xxs TFLite and its metadata.json.
- Run GLR edge\_xxs on a mid-range Android phone and an iPhone through a test harness: time per frame, memory, app-size cost. Target under 150 ms per frame on a mid-range phone.
- Accuracy: Mohan + 2–3 volunteers (adults, written consent), 10 sessions each over 2 weeks, same lighting. Compare Android ratios with the iPhone TrueDepth result on the same day. Decide the noise band.
- Go only if week-to-week noise for the ratios is clearly smaller than the change people care about; otherwise keep D off and ship A–C.

### Phase 1 — 3D template face for the colour map (A)

- Bundle the decimated template mesh (\~200–400 KB) and draw it with shading; colour each zone by change since week 1 (blue slimmer, orange fuller, grey within noise), same rules as today.
- No model, no camera change, no new permission.

### Phase 2 — GLR landmarks on the phone (B)

- Add flutter\_litert; ship GLR edge\_xxs (try an int8 version to cut \~33 MB to \~9 MB, check accuracy holds), or download it on first use from HUX storage.
- Use it for Recovery check-ins only (still frames); keep MediaPipe for the live Mirror.
- Drop frames whose key-point uncertainty is high; keep “median of three tries”.
- Re-run the Recovery tests; compare with MediaPipe on the bench videos.

### Phase 3 — On-phone fitter (C)

- Dart Gauss-Newton fit of pose + expression (+ \~20 identity values shared across frames) to the 729 points, using the landmark-row bases from Phase 0. Unit tests with synthetic heads from Phase 0.
- Neutral-face gate on Android (open jaw, smile, puffed cheeks rejected), matching the iPhone ARKit gate.
- Face balance computed on the pose-corrected shape.

### Phase 4 — Android Face check estimate (D, only if Phase 0 passes)

- Ratios, not millimetres; label “estimate”; wider noise band from the bench; same weekly flow, same wording rules (slimmer / fuller / steady, never a score, never from one scan).
- iPhone keeps the TrueDepth path.

## 5. Rules that carry over

- Frames stay in memory on the phone; nothing is recorded, saved or sent.
- Store only the final numbers. Never store GNM identity values, landmarks or meshes of the user.
- Wellness tracking, not a medical measurement. No diagnosis, no beauty or health score from the face.
- Adults only for face features; consent screen unchanged; privacy policy gets one line naming the on-device landmark model.
- Credit: Apache 2.0 notice and the GNM citation in the app’s licences page.

## 6. Costs and open questions

- App size: +\~3–10 MB (int8 GLR + bases + mesh) or a first-use download.
- New dependency flutter\_litert; LiteRT on the iOS simulator is unreliable, so tests need a real phone.
- Monocular 3D has no true scale: ratios only on Android unless validated.
- GNM Prediction is days old; pin versions and re-check the repo before each phase.
- Decision for Mohan: run Phase 0 now, or after the other open development items.

## Sources

- [GNM repository](https://github.com/google/GNM)
- [GNM Prediction README](https://github.com/google/GNM/tree/main/gnm/prediction)
- [GLR model card](https://github.com/google/GNM/blob/main/gnm/prediction/models/cards/glr_head_v4_0.md)
- [GMR model card](https://github.com/google/GNM/blob/main/gnm/prediction/models/cards/gmr_head_v4_0.md)
- [GNM Shape README](https://github.com/google/GNM/tree/main/gnm/shape)
- [GNM project page](https://google.github.io/GNM/)
- [GNM Head technical report, arXiv 2607.23687](https://arxiv.org/abs/2607.23687)
- [flutter\_litert on pub.dev](https://pub.dev/packages/flutter_litert)

## 7. Status (23 Dec 2026)

| Phase | Status | Key results |
| --- | --- | --- |
| 0 Bench | Done | GNM pinned at 2852a99. Small face-point model 33 MB, \~117 ms per photo on Mac CPU, found a face in 18/18 photos (MediaPipe 10/18). |
| 1 3D colour map | Done, in app | GNM average head (76 KB), 9 zones from GNM’s own regions, drag to turn, outline fallback. |
| 2 Face points for check-ins | Done, awaiting iPhone timing | Facing-camera steadiness: GNM nose line ±0.22°, balance ±0.27 % vs MediaPipe ±0.29°, ±0.52 %. Model downloaded once from HUX storage, SHA-256 checked; MediaPipe fallback. Check-ins record their method; v2 series get their own week 1. |
| 3 Phone fitter | Done, awaiting iPhone timing | 170 shape + 60 expression components (923 KB). Synthetic heads: pose error <0.15°. Real photos: relaxed face 1.2–1.8, smile / puffed cheeks 2.7–3.2; limits: turn ±3°, tilt ±10°, relaxed below 2.0. Head shape fitted once per check-in, pose + expression per frame. |
| 4 Android Face check estimate | Not started | Needs accuracy sessions: several adults, 10 sessions each over 2 weeks, Android estimate vs iPhone TrueDepth on the same day. |

Open points: limits come from one person in one sitting; confirm with more people. Privacy policy updated for the model download and the model-head map.
