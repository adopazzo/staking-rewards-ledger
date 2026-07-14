#!/usr/bin/env bash
set -euo pipefail

OUT_DIR="${OUT_DIR:-${1:-build}}"
CONTRACT="${2:-StakingRewards}"
SOLC_BIN="${SOLC_BIN:-solc}"

if ! command -v "$SOLC_BIN" >/dev/null 2>&1; then
  printf 'solc not found: %s\n' "$SOLC_BIN" >&2
  exit 3
fi

if ! mkdir -p "$OUT_DIR"; then
  printf 'cannot create output directory: %s\n' "$OUT_DIR" >&2
  exit 2
fi

"$SOLC_BIN" --version
"$SOLC_BIN" --bin --abi --optimize --output-dir "$OUT_DIR" StakingRewards.sol
printf 'wrote %s/%s.abi and %s/%s.bin\n' "$OUT_DIR" "$CONTRACT" "$OUT_DIR" "$CONTRACT"
