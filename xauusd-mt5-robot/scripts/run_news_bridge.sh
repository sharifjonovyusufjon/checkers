#!/usr/bin/env bash
# Mac helper: run the XAUUSD news bridge and refresh news_events.json.
# No credentials. Safe to use with launchd or a Terminal tab beside MT5.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PY_DIR="$ROOT/python"
OUT="${NEWS_OUT:-$ROOT/data/news_events.json}"
INTERVAL="${NEWS_INTERVAL:-180}"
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

# Optional: also copy into MT5 Common/Files for FILE_COMMON reads.
sync_mt5() {
  if [[ -n "$MT5_COMMON_FILES" ]]; then
    mkdir -p "$MT5_COMMON_FILES"
    cp -f "$OUT" "$MT5_COMMON_FILES/news_events.json"
    echo "synced → $MT5_COMMON_FILES/news_events.json"
  fi
}

if [[ "${1:-}" == "--once" ]]; then
  "$PYTHON" -m news_bridge.run --out "$OUT" --once
  sync_mt5
  exit 0
fi

echo "XAUUSD news bridge starting (interval=${INTERVAL}s) → $OUT"
echo "Tip: export MT5_COMMON_FILES=\"\$HOME/Library/Application Support/MetaQuotes/Terminal/Common/Files\""
while true; do
  "$PYTHON" -m news_bridge.run --out "$OUT" --once || echo "bridge tick failed (will retry)"
  sync_mt5 || true
  sleep "$INTERVAL"
done
