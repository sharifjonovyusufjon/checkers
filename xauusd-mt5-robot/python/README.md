# Python news bridge (Mac)

Scaffold only — writes `news_events.json` for the MQL5 `NewsGate`.

```bash
cd xauusd-mt5-robot/python
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
python -m news_bridge.run --once
python -m news_bridge.run --interval 180
```

Copy or symlink `../data/news_events.json` into MT5 `Common/Files/` so the EA can read `InpNewsFile=news_events.json` with `FILE_COMMON`.

Phase 0 does **not** scrape Investing/FF. Use `--no-sample` later to emit `status=unknown` (EA fail-closed) when scrapers return empty.
