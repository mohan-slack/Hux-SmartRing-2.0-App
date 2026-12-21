# Lab-reading test bench

Phase 1 of "MedGemma 2 as HUX's core": measure, before anything ships,
how well each reader turns a lab report into lines (test, value, unit,
printed range). Targets from the plan:

- **95%** of lines exactly right
- **0** lines wrong *and* shown as fact (wrong lines must be flagged for the user)

Two readers are scored on the same reports:

- `rules` — today's on-phone parser (`lib/core/vault/lab_parser.dart`)
- `medgemma` — MedGemma 2 E4B on a Mac, through the LiteRT-LM CLI

Every model line goes through the number check first
(`lib/core/vault/number_check.dart`): a value or range end that is not
printed on the report is flagged, exactly as the app will do.

## Try it (made-up sample, no setup)

    dart run tool/lab_bench.dart --dir tool/bench/example

`rules` should pass. `medgemma` fails on purpose: the sample answer converts
"2.1 lakhs" to 210000, which is not printed on the report — the number check
flags it, so the score shows it as flagged rather than exact.

## Real data

Use only reports collected **with consent and de-identified** (no names,
phone numbers, IDs, addresses, doctor names). They stay in `bench_data/`,
which is git-ignored. Never commit them, upload them, or paste them in chat.

    bench_data/
      reports/<id>.txt    report text, one row per line
      truth/<id>.json     hand-typed truth (same shape as the example)
      medgemma/<id>.json  written by run_medgemma.sh

- **Report text.** PDFs with a text layer: `pdftotext -layout report.pdf reports/<id>.txt`
  (poppler: `brew install poppler`). Photos and scans: use the text HUX's own
  on-phone reader produces. This bench measures *reading the text*; camera
  and OCR quality are a separate test.
- **Truth.** Type every test result on the report, exactly as printed:
  `lab`, `format` (`pdf` / `photo` / `print`), `language` (`en` / `hi-en`),
  and `lines`. Any result missing from the truth is counted as a made-up
  line when a reader finds it, so the truth must be complete.
- **Draft helper.** `dart run tool/bench/draft_truth.dart <id> [--force]` pre-fills
  the truth from both readers. Every line is marked `"verify": true` and the
  bench skips the file until no line has it — check each value against the
  PDF, not against the draft (a mistake both readers share would otherwise
  pass as "exact"). Disagreements come with both `candidates` and an empty
  value for you to fill; tests both readers missed must be added by hand.
- **Mix.** The plan's set: 500 reports across Thyrocare, Dr Lal PathLabs,
  SRL/Agilus, Metropolis, Apollo and small local labs; printed, photographed
  and PDF; English and Hindi-English.

## Run MedGemma

1. Accept the HAI-DEF Terms of Use and Prohibited Use Policy on
   https://huggingface.co/litert-community/medgemma-2-e4b-it-litert-lm
2. `uv tool install litert-lm` (or `pip install --upgrade litert-lm`; v0.20.1 or later, Python 3.11+)
3. `hf auth login` (or `export HF_TOKEN=...` in your shell only — never in a file in this repo)
4. `tool/bench/run_medgemma.sh bench_data gpu` — the first run downloads 4.69 GB
5. `dart run tool/lab_bench.dart`

Results land in `bench_data/results/<reader>-<date>.md` with breakdowns by
lab, format and language, plus every line to fix. The command exits with
code 1 if a reader misses a target. Re-run on every model or prompt change.

The prompt is `tool/bench/lab_prompt.txt`. It asks only to copy numbers as
printed — no explaining or diagnosing (HAI-DEF prohibited-use policy).
