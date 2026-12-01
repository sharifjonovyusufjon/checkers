# XAUUSD MT5 Auto-Trading Robot / Avto-Trading Robot

**Status:** Bosqich 0 — scaffold only (no live trading logic yet)  
**Deploy:** MacBook + MetaTrader 5  
**Symbol default:** `XAUUSD` (EA input)  
**Architecture:** MQL5 EA + Python news bridge (`news_events.json`)

> No secrets in this repo. Never put MT5 passwords, API keys, or account numbers in config files.

---

## O‘zbekcha — Mac MT5 ga o‘rnatish (qisqa)

1. **Demo hisob** oching (real oldidan majburiy).
2. MT5 (Mac) da Market Watch ga **XAUUSD** qo‘shing (broker nomi `XAUUSDm` bo‘lishi mumkin — EA input da yozing).
3. `mql5/` ichidagi fayllarni nusxalang:
   - `Experts/XauUsdRobot.mq5` → `~/Library/Application Support/MetaQuotes/Terminal/<ID>/MQL5/Experts/`
   - `Include/` → `.../MQL5/Include/xauusd-mt5-robot/` (yoki Include ildiziga moslashtiring)
4. MetaEditor da **Compile**. Chart (M15) ga EA ni tashlang.
5. Inputs (locked defaults):
   - Risk per trade: **0.5%**
   - Max daily loss: **20%**
   - Blackout: **30 / 30** min
   - Strategies: TrendPullback **ON**, Breakout **ON**, NewsMeanRev **OFF**
   - Max open trades: **1**
6. Python bridge ni shu Mac da ishga tushiring (pastda). Shared `data/news_events.json` yo‘li EA Common Files bilan mos bo‘lsin.
7. Journal: news heartbeat OK, blackout da yangi trade yo‘q, ochiq pozitsiya **hold**.

**Algo Trading** yoqilgan bo‘lsin. Parol faqat MT5 login oynasida.

---

## English — Short Mac deploy

1. Open a **demo** account first.
2. Add your gold symbol to Market Watch; set EA `InpSymbol` if it differs from `XAUUSD`.
3. Copy MQL5 sources into the MT5 data folder under `MQL5/Experts` and `MQL5/Include` (Mac path above).
4. Compile in MetaEditor; attach EA to an **M15** chart (H1 bias is read inside the EA).
5. Keep safe defaults above. Kill-switch / daily loss / news fail-closed are stubs wired for later.
6. Run the Python news bridge so it refreshes `data/news_events.json`. Point the EA `InpNewsFile` at that Common-files relative path.
7. Confirm Experts log: fresh heartbeat, no new entries in blackout, open trades held.

---

## Repo layout

```
xauusd-mt5-robot/
  mql5/
    Experts/XauUsdRobot.mq5
    Include/
      RiskManager.mqh
      NewsGate.mqh
      Orchestrator.mqh
      strategies/...
  python/news_bridge/
  config/                 # examples only — no secrets
  data/news_events.json   # sample drop file
  README.md
```

---

## Python news bridge (Mac)

```bash
cd xauusd-mt5-robot/python
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
python -m news_bridge.run --out ../data/news_events.json --once
# or loop every 3 minutes:
python -m news_bridge.run --out ../data/news_events.json --interval 180
```

Scaffold writes a **sample** high-impact USD event JSON (no live scrape yet). EA treats missing/stale/unknown news as **fail-closed** (no new trades).

Copy/symlink `data/news_events.json` into MT5 `Common/Files/` (or the path your EA input expects) so the Expert can read it.

---

## Locked risk defaults

| Control | Value |
|---------|--------|
| Risk per trade | 0.5% equity |
| Max daily loss | 20% equity |
| Max open trades | 1 |
| Blackout | 30 min before/after high-impact |
| During blackout | no new trades; **hold** open positions |
| Timeframes | M15 entry + H1 bias |

---

## Stub vs next

| Piece | Now | Next |
|-------|-----|------|
| EA shell + inputs | real structure | — |
| Risk / lot / daily loss | stubs | real equity calc + broker contract |
| News gate | fail-closed file read stub | full UTC parse + blackout |
| Strategies | FLAT stubs | TrendPullback / Breakout logic |
| Orchestrator | conflict → FLAT stub | full signal bus |
| Python bridge | sample JSON writer | FF + Investing fetch |

Plan: `docs/xauusd-mt5-robot-plan.md` (project store).
