#!/usr/bin/env bash
# Mac helper: run the XAUUSD news bridge and refresh news_events.json.
# No credentials. Safe to use with launchd or a Terminal tab beside MT5.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PY_DIR="$ROOT/python"
OUT="${NEWS_OUT:-$ROOT/data/news_events.json}"
INTERVAL="${NEWS_INTERVAL:-180}"
# Colon-separated Common/Files dirs. Wine Mac portable MT5 FILE_COMMON is:
#   …/drive_c/Program Files/MetaTrader 5/Common/Files
MT5_COMMON_FILES="${MT5_COMMON_FILES:-}"

cd "$PY_DIR"
if [[ ! -d .venv ]]; then
  python3 -m venv .venv
fi
# shellcheck disable=SC1091
source .venv/bin/activate
pip install -q -r requirements.txt
PYTHON=python3
if [[ -x "$PY_DIR/.venv/bin/python" ]]; then
  PYTHON="$PY_DIR/.venv/bin/python"
fi

# Copy into each MT5 Common/Files target for FILE_COMMON reads.
sync_mt5() {
  if [[ -z "$MT5_COMMON_FILES" ]]; then
    return 0
  fi
  local IFS=':'
  local dir
  # shellcheck disable=SC2086
  for dir in $MT5_COMMON_FILES; do
    [[ -z "$dir" ]] && continue
    mkdir -p "$dir"
    cp -f "$OUT" "$dir/news_events.json"
    echo "synced → $dir/news_events.json"
  done
}

if [[ "${1:-}" == "--once" ]]; then
  "$PYTHON" -m news_bridge.run --out "$OUT" --once
  sync_mt5
  exit 0
fi

echo "XAUUSD news bridge starting (interval=${INTERVAL}s) → $OUT"
echo "Tip (Wine Mac FILE_COMMON): MT5_COMMON_FILES=\"\$HOME/Library/Application Support/net.metaquotes.wine.metatrader5/drive_c/users/user/AppData/Roaming/MetaQuotes/Terminal/Common/Files\""
while true; do
  "$PYTHON" -m news_bridge.run --out "$OUT" --once || echo "bridge tick failed (will retry)"
  sync_mt5 || true
  sleep "$INTERVAL"
done
