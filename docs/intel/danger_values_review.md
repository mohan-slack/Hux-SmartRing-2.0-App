# Danger values — for doctor review

HUX Health Intelligence never explains a result past these limits. It shows a
fixed card instead: "Contact a doctor today" (and 112 if the person feels very
unwell). The table is used by `lib/core/intel/danger_values.dart`.

**HUX ships no values of its own.** Until a registered doctor fills this table
and signs below, `DangerTable.current` stays empty and AI explanations stay off.

How to fill:

- One row per test. Leave a cell empty for "no threshold on this side".
- Thresholds are inclusive: "at or below" / "at or above".
- Write the unit the threshold is in, exactly as Indian labs print it. A report
  in another unit is not converted: HUX treats that line as "can't check" and
  doesn't explain it.
- Adults only. Children's reports are out of scope for v1.
- Add a row for any test you think needs one that isn't listed.

| Test | Unit | Danger at or below | Danger at or above | Note |
|---|---|---|---|---|
| Haemoglobin |  |  |  |  |
| Total WBC count |  |  |  |  |
| Platelet count |  |  |  |  |
| RBC count |  |  |  |  |
| PCV |  |  |  |  |
| MCV |  |  |  |  |
| ESR |  |  |  |  |
| HbA1c |  |  |  |  |
| Fasting blood sugar |  |  |  |  |
| Post-meal blood sugar |  |  |  |  |
| Random blood sugar |  |  |  |  |
| Total cholesterol |  |  |  |  |
| LDL cholesterol |  |  |  |  |
| HDL cholesterol |  |  |  |  |
| Triglycerides |  |  |  |  |
| VLDL cholesterol |  |  |  |  |
| Creatinine |  |  |  |  |
| Urea |  |  |  |  |
| BUN |  |  |  |  |
| Uric acid |  |  |  |  |
| eGFR |  |  |  |  |
| TSH |  |  |  |  |
| T3 |  |  |  |  |
| T4 |  |  |  |  |
| Free T4 |  |  |  |  |
| Free T3 |  |  |  |  |
| Vitamin B12 |  |  |  |  |
| Vitamin D |  |  |  |  |
| SGPT (ALT) |  |  |  |  |
| SGOT (AST) |  |  |  |  |
| Alkaline phosphatase |  |  |  |  |
| GGT |  |  |  |  |
| Total bilirubin |  |  |  |  |
| Albumin |  |  |  |  |
| Total protein |  |  |  |  |
| Sodium |  |  |  |  |
| Potassium |  |  |  |  |
| Chloride |  |  |  |  |
| Calcium |  |  |  |  |
| Serum iron |  |  |  |  |
| Ferritin |  |  |  |  |
| CRP |  |  |  |  |
| PSA |  |  |  |  |

Reviewed by (name, registration number): ____________________

Date: ____________

After sign-off, a developer copies the rows into `DangerTable.current` with
`reviewedBy` and `reviewedOn`, and a test pins every row.
