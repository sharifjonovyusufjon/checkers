# Python news bridge (Mac) — Phase 2

Dual-source calendar → `news_events.json` for MQL5 `NewsGate`.

**Sources:** Forex Factory (JSON mirror + HTML fallback) + Investing.com (POST + widget HTML).  
**No credentials.** If both fail → `status=unknown`. EA NewsGate is **fail-open** (trade on candles unless a confirmed high-impact blackout is present).

## Quick start

```bash
cd xauusd-mt5-robot
./scripts/run_news_bridge.sh --once

# loop every 3 minutes + optional MT5 sync:
export MT5_COMMON_FILES="$HOME/Library/Application Support/MetaQuotes/Terminal/Common/Files"
./scripts/run_news_bridge.sh
```

Or module form:

```bash
cd xauusd-mt5-robot/python
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
python -m news_bridge.run --once
python -m news_bridge.run --interval 180
# offline parser check:
python -m news_bridge.run --fixtures --once
```

## Flags

| Flag | Meaning |
|------|---------|
| `--once` | Single write then exit |
| `--interval N` | Loop seconds (default 180) |
| `--fixtures` | Parse packaged fixtures (no network) |
| `--sample` | If both sources fail, write sample `ok` JSON (wiring only) |

Default failure mode (no `--sample`): `status=unknown`, empty events, fresh `heartbeat_utc`.
