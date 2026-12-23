#!/usr/bin/env bash
# Runs MedGemma 2 E4B on every bench report and saves its JSON answer to
# bench_data/medgemma/<id>.json for tool/lab_bench.dart to score.
#
# Long reports (full-body check-ups run to 20+ pages) don't fit the
# model's 8,192-token window, so each report is split at page breaks
# into chunks of about CHUNK_CHARS characters, every chunk is read
# separately, and the answers are merged (same test + value kept once).
# Phones will have the same limit, so the app will chunk the same way.
#
# Before the first run (see tool/bench/README.md):
#   1. Accept the HAI-DEF terms on
#      https://huggingface.co/litert-community/medgemma-2-e4b-it-litert-lm
#   2. uv tool install litert-lm      (or: pip install --upgrade litert-lm; v0.20.1+)
#   3. hf auth login                  (or export HF_TOKEN in your shell — never commit it)
#
# Usage: tool/bench/run_medgemma.sh [bench_dir] [gpu|cpu]
#        CHUNK_CHARS=8000 tool/bench/run_medgemma.sh   (smaller chunks)
#        FORCE=1 tool/bench/run_medgemma.sh            (redo finished reports)
set -euo pipefail

DIR="${1:-bench_data}"
BACKEND="${2:-gpu}"
CHUNK_CHARS="${CHUNK_CHARS:-12000}"
HERE="$(cd "$(dirname "$0")" && pwd)"
PROMPT_HEAD="$(cat "$HERE/lab_prompt.txt")"
mkdir -p "$DIR/medgemma" "$DIR/medgemma_raw"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

shopt -s nullglob
for report in "$DIR"/reports/*.txt; do
  id="$(basename "$report" .txt)"
  out="$DIR/medgemma/$id.json"
  if [[ -s "$out" && "${FORCE:-0}" != "1" && "$(cat "$out")" != "[]" ]]; then
    echo "skip $id (done)"
    continue
  fi

  # Split at page breaks (form feed from pdftotext), packing pages into
  # chunks; a single page longer than the limit is split by lines.
  rm -f "$WORK"/chunk-*
  python3 - "$report" "$WORK" "$CHUNK_CHARS" <<'PY'
import sys
path, work, limit = sys.argv[1], sys.argv[2], int(sys.argv[3])
text = open(path, encoding="utf-8", errors="replace").read()
pieces = []
for page in text.split("\f"):
    lines = [l for l in page.split("\n") if l.strip()]
    block = ""
    for line in lines:
        if len(block) + len(line) + 1 > limit and block:
            pieces.append(block)
            block = ""
        block += line + "\n"
    if block:
        pieces.append(block)
chunks, cur = [], ""
for p in pieces:
    if len(cur) + len(p) > limit and cur:
        chunks.append(cur)
        cur = ""
    cur += p
if cur.strip():
    chunks.append(cur)
for i, c in enumerate(chunks):
    open(f"{work}/chunk-{i:03d}.txt", "w", encoding="utf-8").write(c)
PY
  chunks=("$WORK"/chunk-*.txt)
  echo "reading $id (${#chunks[@]} part(s))"
  start=$(date +%s)
  : > "$DIR/medgemma_raw/$id.txt"
  for chunk in "${chunks[@]}"; do
    part="$(basename "$chunk" .txt)"
    echo "===== $part =====" >> "$DIR/medgemma_raw/$id.txt"
    litert-lm run \
      --from-huggingface-repo=litert-community/medgemma-2-e4b-it-litert-lm \
      medgemma-2-e4b-it.litertlm \
      --backend="$BACKEND" \
      --max-num-tokens=8192 \
      --prompt="$PROMPT_HEAD
$(cat "$chunk")" > "$WORK/$part.out" 2>&1 || echo "  model error on $id $part (see $DIR/medgemma_raw/$id.txt)"
    cat "$WORK/$part.out" >> "$DIR/medgemma_raw/$id.txt"
  done
  echo "  $(( $(date +%s) - start ))s"

  # Keep only the JSON arrays from the answers and merge them; anything
  # unreadable becomes []. Same test + value from two pages is kept once.
  python3 - "$WORK" "$out" <<'PY'
import glob, json, sys
work, out = sys.argv[1], sys.argv[2]
merged, seen = [], set()
for path in sorted(glob.glob(f"{work}/chunk-*.out")):
    raw = open(path, encoding="utf-8", errors="replace").read()
    start, end = raw.find("["), raw.rfind("]")
    try:
        data = json.loads(raw[start:end + 1]) if start >= 0 and end > start else []
    except ValueError:
        data = []
    for row in data if isinstance(data, list) else []:
        if not isinstance(row, dict):
            continue
        key = (str(row.get("test", "")).strip().lower(), str(row.get("value")))
        if key in seen:
            continue
        seen.add(key)
        merged.append(row)
json.dump(merged, open(out, "w"), indent=1)
PY
done
echo "done — now: dart run tool/lab_bench.dart --dir $DIR"
