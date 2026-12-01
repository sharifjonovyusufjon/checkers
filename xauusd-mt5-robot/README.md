# XAUUSD MT5 Auto-Trading Robot / Avto-Trading Robot

**Status:** Bosqich 1 — strategy modules + gated execution path  
**Deploy:** MacBook + MetaTrader 5  
**Symbol default:** `XAUUSD` (EA input)  
**Architecture:** MQL5 EA + Python news bridge (`news_events.json`)

> No secrets in this repo. Never put MT5 passwords, API keys, or account numbers in config files.  
> **Demo first.** `InpAllowLiveOrders` defaults to **false** (signals log only until you opt in).

---

## O‘zbekcha — Mac MT5 ga o‘rnatish (qisqa)

1. **Demo hisob** oching (real oldidan majburiy).
2. MT5 (Mac) da Market Watch ga **XAUUSD** qo‘shing (broker nomi `XAUUSDm` bo‘lishi mumkin — EA input da yozing).
3. `mql5/` ichidagi fayllarni nusxalang:
   - `Experts/XauUsdRobot.mq5` → `~/Library/Application Support/MetaQuotes/Terminal/<ID>/MQL5/Experts/`
   - `Include/` → `.../MQL5/Include/` (Experts yonidagi `Include/` daraxti saqlansin: `RiskManager.mqh`, `strategies/`, …)
4. MetaEditor da **Compile**. Chart (**M15**) ga EA ni tashlang (H1 bias EA ichida).
5. Inputs (locked defaults):
   - Risk per trade: **0.5%**
   - Max daily loss: **20%**
   - Blackout: **30 / 30** min; ochiq pozitsiya **hold**
   - Strategies: TrendPullback **ON**, Breakout **ON**, NewsMeanRev **OFF**
   - Max open trades: **1**
   - `InpAllowLiveOrders=false` — avval loglarni tekshiring; demo da `true` qiling
6. Python bridge ni shu Mac da ishga tushiring. `news_events.json` ni MT5 `Common/Files/` ga qo‘ying.
7. Journal: news heartbeat OK; blackout da yangi trade yo‘q; signal + (opt-in) order.

**Algo Trading** yoqilgan bo‘lsin. Parol faqat MT5 login oynasida.

---

## English — Short Mac deploy

1. Open a **demo** account first.
2. Add your gold symbol to Market Watch; set EA `InpSymbol` if needed.
3. Copy `mql5/Experts` + `mql5/Include` into the MT5 data folder (keep relative includes).
4. Compile; attach to an **M15** chart.
5. Keep locked risk defaults. Leave `InpAllowLiveOrders=false` until Journal shows clean signals/gates; then enable on **demo**.
6. Run the Python news bridge; place `news_events.json` in `Common/Files/`.
7. Confirm: fail-closed news, blackout holds opens, max 1 position, magic/comment tags per strategy.

---

## Phase 1 — what was implemented

| Module | Behavior |
|--------|----------|
| **S_TrendPullback** | H1 EMA50/200 bias + ADX chop filter; M15 EMA21 pullback + confirm candle; ATR×1.5 SL; TP at RR≥1.5 |
| **S_Breakout** | Last N M15 bars range break on close; ATR expansion + tick-volume filter; SL outside range (ATR-capped); RR≥1.5 |
| **S_NewsMeanRev** | Spike (body≥ATR×1.8) + exhaustion reclaim toward EMA; coded, **default OFF** |
| **Orchestrator** | ON modules vote; opposite directions → **FLAT**; same direction → highest confidence |
| **NewsGate** | Fail-closed; 30/30 blackout blocks **new** trades only (hold opens) |
| **RiskManager** | 0.5% lot sizing, 20% daily loss kill, max 1 open (magic base..base+10) |
| **TradeExecutor** | Market entry with SL/TP; magic = base+offset; comment `XAU\|Strategy`; spread + RR re-check |

Magic offsets: TrendPullback `+1`, Breakout `+2`, NewsMeanRev `+3`.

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
      TradeExecutor.mqh
      IndicatorUtil.mqh
      strategies/...
  python/news_bridge/
  config/
  data/news_events.json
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
python -m news_bridge.run --out ../data/news_events.json --interval 180
```

Phase 0/1 bridge still writes **sample** JSON (no live FF/Investing scrape). Missing/stale/unknown → EA **fail-closed**.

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
| Live orders | opt-in (`InpAllowLiveOrders`) |

---

## Real vs still stub

| Piece | Now | Still stub / next |
|-------|-----|-------------------|
| TrendPullback / Breakout | real signal logic | Strategy Tester tuning on your broker |
| NewsMeanRev | real logic, default OFF | demo isolation before enabling |
| Orchestrator + gates | real | — |
| Order path | real, gated + opt-in | trailing / partial TP later |
| Lot formula | broker tick-based | verify contract size on your Mac MT5 |
| NewsGate JSON | minimal string parse | full multi-event walk |
| Python bridge | sample writer | FF + Investing fetch |

Plan: project store `docs/xauusd-mt5-robot-plan.md`.
