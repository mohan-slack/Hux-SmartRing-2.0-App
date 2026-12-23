# Face fat scan — research

Dec 4, 2026 · @Mohan

## Verdict

**Build it, but measure face shape change in millimetres, not "face fat %".** No clinic measures face fat as a percentage, so a "90% accurate face fat %" can't be checked against anything. What an iPhone's Face ID camera *can* do is measure the face to under 1 mm against a clinical 3D scanner. That is precise enough to see change week to week, before other people notice it.

What HUX promises: "Your cheeks and jawline are 1.8 mm slimmer than last week", shown on a 3D mesh of your face, with a plain-language note and a confidence level. The 90% target becomes two testable claims:

1. **Repeatable:** scan the same face twice in a row and 9 of 10 pairs agree within 1 mm.
2. **Right direction:** over 4 weeks, 9 of 10 users' face trend agrees with their scale-weight trend.

"Nobody does this" isn't quite true: photo apps already sell a face fat % (CameraFit on Android). HUX is different in three ways: a real 3D depth scan instead of a flat photo; the same pose every week, guided by a ghost overlay; and your sleep data to explain puffiness.

## What the science says

Face shape tracks body weight well, and a phone's depth camera is precise enough to see small changes. No study has validated a face fat percentage against MRI or DXA in phones.

| Finding | Number | Source |
| --- | --- | --- |
| People judge BMI from a face alone | r = 0.71 across studies (n = 458) | [de Jager 2018 meta-analysis](https://pmc.ncbi.nlm.nih.gov/articles/PMC6308207/) |
| Smallest change people notice in a face | About 1.3 BMI units (male) and 1.6 (female). For a 175 cm person, 1.3 units is about 4 kg. | [de Jager 2018, citing Re et al.](https://pmc.ncbi.nlm.nih.gov/articles/PMC6308207/) |
| Face measures that move with weight | Width-to-height ratio, cheek-to-jaw width, perimeter-to-area, lower-face outline | [de Jager 2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC6308207/) |
| Cheek fat and belly (visceral) fat | Strongly linked (Levine 1998) | [de Jager 2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC6308207/) |
| iPhone Face ID scan vs a clinical 3D scanner | 0.86 ± 0.31 mm average difference; 97% of landmarks within 2 mm | [Andrews 2023](https://pmc.ncbi.nlm.nih.gov/articles/PMC10172784/) |
| AI guessing BMI from flat photos | Best error about 1.04 BMI units, on curated social-media datasets | [Siddiqui 2020](https://arxiv.org/abs/2010.07442) |

What this means for HUX: weekly change is often below what a mirror or friends can see (about 4 kg). Being able to show that change in millimetres is the hook. Photo-only AI is about one BMI unit off on clean datasets and worse on real selfies, so a flat photo can't support a 90% claim.

## Who does this today

Face fat apps exist, but all of them guess from a flat photo. None uses a 3D depth scan, the same pose every week, or the user's sleep and weight data.

| App | What it claims | How | Gap |
| --- | --- | --- | --- |
| [CameraFit](https://play.google.com/store/apps/details?id=com.daimontech.camerafit&hl=en_IN) (Android) | Face fat % from one photo: cheek volume, jawline, double chin, puffiness; tracks over time | AI on a 2D photo | No depth; light and angle swing the number |
| Looksmax apps (Umax, LooxUP and others, per [Lookist's comparison](https://lookist.app)) | Jawline and attractiveness scores | 2D photo AI | Beauty ratings, not health; body-image risk |
| Body fat photo apps (ScanFit, LeanLens, Zafit) | Whole-body fat % from front and side photos | 2D photo AI | Body, not face |
| 3D body scanners (Bodymapp, 3DLOOK) | Body measurements, body fat estimate | Phone 3D or photos | Body, not face |

The gap HUX fills: a millimetre-level 3D face scan that compares like with like each week, and explains puffiness from your own sleep data.

## What "90% accuracy" can mean

Pick a claim that can be tested, then test it before launch.

| Claim | Achievable? | How to test |
| --- | --- | --- |
| Face fat % within 10% of the true value | No: there's no true value to compare against without MRI | Not testable in a phone app |
| **Repeat scans agree within 1 mm, 9 times in 10** | Yes on iPhones with Face ID (0.86 mm against a clinical scanner) | 30 people, 2 scans each, 2 minutes apart |
| **Face trend matches scale-weight trend, 9 times in 10** | Likely, with weekly scans and 2+ kg of change | 30 people for 4 weeks, weekly scan plus scale weight |
| Face change converted to kg | Only as a range ("about 1–2 kg") | Fit the conversion from the 4-week study |

Android phones mostly have no depth camera. There, use 478 face landmarks for ratios only, labelled "estimate", and don't make the 90% claim.

## The HUX design

The wow is step 2, the live mesh; the trust comes from steps 1 and 5, the same pose every week. Much of it already exists: the Face3D depth channel and the cheek and nose measures built for Recovery.

*Diagram: Weekly face scan: same pose, millimetre change (Face scan loop · 6 steps, weekly)*

every 7 days\
1 Capture · Face ID camera, arm's length · Ghost outline of last scan · Same time each morning\
2 Live mesh · Wireframe fitted to the face · Scan sweep while still, 3 s · Feels like HUX, not a selfie\
3 HUX reads it · Cheek width, jaw-to-neck line · Lower-face volume vs baseline · Repeat check: within 1 mm?\
4 Reminder · Day 7, same time and light · Lock screen: no body words\
5 Re-scan · Aligned to week 1 pose · Flags puffiness: sleep, cycle\
6 Result · Colour map: blue = slimmer · e.g. cheeks -1.8 mm, jaw -2.1 · Confidence + one plain line

On the result screen the number comes first ("1.8 mm slimmer"), then the colour map, then the conversion as a range ("about what 1–2 kg of body change usually shows"). If last night was short or the cycle phase can cause puffiness, the result says the change may be hidden. Show a trend after 3 scans, never a verdict from one.

## Risks and rules

- **Body image.** A "face fat" score can feed unhealthy dieting. Use neutral words ("slimmer", "fuller", "steady"), no beauty or attractiveness score, no ranking against others. Hide the feature below 18 and stop at a healthy floor.
- **Puffiness isn't fat.** Short sleep, salt, alcohol, crying, time of day and the menstrual cycle all swell the face for hours. Scan at the same time each morning, and flag the result when last night's sleep or cycle phase may be to blame.
- **Store review.** Apple rejects health apps that claim measurement accuracy they can't back up. Say "measures face shape", show the confidence, and keep the 4-week study on file.
- **Face data.** Depth maps are biometric. Keep scans encrypted on the phone, never upload them, never use them for ads, and ask for consent once with a plain explanation.
- **The "skull" visual is an illustration.** Draw a mesh fitted to the face; never show bone, fat layers or anything medical-looking as if it were measured.

## Sources

- [de Jager, Coetzee, Coetzee 2018: Facial adiposity, attractiveness and health — review and meta-analysis](https://pmc.ncbi.nlm.nih.gov/articles/PMC6308207/)
- [Andrews et al. 2023: Validation of 3D facial imaging captured with iPhone TrueDepth](https://pmc.ncbi.nlm.nih.gov/articles/PMC10172784/)
- [Siddiqui et al. 2020: AI-based BMI inference from facial images](https://arxiv.org/abs/2010.07442)
- [CameraFit: Face Fat % Estimate (Google Play)](https://play.google.com/store/apps/details?id=com.daimontech.camerafit&hl=en_IN)
- [Lookist: face analysis apps compared](https://lookist.app)
- HUX code: Face3D channel and cheek/nose depth measures already in recovery.dart and face3d.dart
