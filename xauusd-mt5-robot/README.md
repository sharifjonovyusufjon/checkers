# XAUUSD MT5 Auto-Trading Robot / Avto-Trading Robot

**Status:** Bosqich 2 — dual-source news bridge + multi-event NewsGate  
**Deploy:** MacBook + MetaTrader 5  
**Symbol default:** `XAUUSD` (EA input)  
**Architecture:** MQL5 EA + Python news bridge (`news_events.json`)

> No secrets in this repo. Never put MT5 passwords, API keys, or account numbers in config files.  
> **Demo first.** `InpAllowLiveOrders` defaults to **false**.

---

## O‘zbekcha — Mac MT5 + news bridge

1. **Demo hisob** oching.
2. Market Watch ga **XAUUSD** qo‘shing; kerak bo‘lsa `InpSymbol` ni o‘zgartiring.
3. `mql5/Experts` va `mql5/Include` ni MT5 data folder ga nusxalang, **Compile**, GOLD chart ga ulash (bir instance M1/M5/M15 entry TF larini o‘zi baholaydi).
4. News bridge ni ishga tushiring (pastda) — `news_events.json` ni `Common/Files/` ga qo‘ying.
5. Locked defaults: risk **0.5%**, daily loss **20%**, blackout **30/30** (hold), max open **1**, NewsMeanRev **OFF**.
6. Avval `InpAllowLiveOrders=false`; Journal da news heartbeat + signal OK bo‘lgach demo da `true`.

### News bridge (Terminal)

```bash
cd xauusd-mt5-robot
chmod +x scripts/run_news_bridge.sh
# Wine Mac MetaTrader.app FILE_COMMON (EA prints TerminalInfoString TERMINAL_COMMONDATA_PATH):
export MT5_COMMON_FILES="$HOME/Library/Application Support/net.metaquotes.wine.metatrader5/drive_c/users/user/AppData/Roaming/MetaQuotes/Terminal/Common/Files:$HOME/Library/Application Support/net.metaquotes.wine.metatrader5/drive_c/Program Files/MetaTrader 5/MQL5/Files"
./scripts/run_news_bridge.sh          # loop
./scripts/run_news_bridge.sh --once   # bir marta
```

### launchd (fon rejim)

1. `scripts/com.tra.xauusd.newsbridge.plist.example` ni nusxalang → `~/Library/LaunchAgents/com.tra.xauusd.newsbridge.plist`
2. Ichidagi `/ABSOLUTE/PATH/...` va `Users/YOU/...` ni o‘z Mac yo‘lingizga almashtiring.
3. `launchctl load ~/Library/LaunchAgents/com.tra.xauusd.newsbridge.plist`
4. Log: `/tmp/xauusd-newsbridge.out.log`

---

## English — Mac deploy + bridge beside MT5

1. Demo account; attach compiled EA on a **GOLD** chart (any period — entries use `InpUseEntryM1/M5/M15`).
2. Run the news bridge on the same Mac so `news_events.json` stays fresh.
3. Point EA `InpNewsFile=news_events.json` (FILE_COMMON). Sync via `MT5_COMMON_FILES` env in the shell script.
4. Keep `InpAllowLiveOrders=false` until gates look clean; then enable on demo only.
5. Optional multi-chart: attach the same EA on M1/M5/M15 with the **same** `InpMagic` / risk — `RiskManager` still enforces max 1 open across them.

**Simple loop:** `./scripts/run_news_bridge.sh`  
**Background:** copy the launchd plist example, fix absolute paths, `launchctl load …`.

If **both** calendars fail, bridge may write `status=unknown`. The EA is **fail-open**: missing/stale/unknown news is treated as *no active blackout* and candle strategies keep trading. New entries are blocked only during a confirmed timed high-impact blackout window.

---

## Phase 2 — news pipeline

| Piece | Behavior |
|-------|----------|
| Forex Factory | Weekly JSON mirror + HTML fallback; retries; high-impact USD/XAU |
| Investing.com | POST calendar API + widget HTML fallbacks; retries; high-impact USD/XAU |
| Merge | Fuzzy dedupe by currency+time+title; union `sources` |
| JSON | `heartbeat_utc`, `status` (`ok` / `unknown`), `events[]` with UTC `time_utc` |
| NewsGate | Multi-event walk; 30/30 blackout only on confirmed timed high-impact; missing/stale/unknown → ALLOW (fail-open) |

---

## Repo layout

```
xauusd-mt5-robot/
  mql5/…
  python/news_bridge/     # fetch_ff, fetch_investing, run
  scripts/run_news_bridge.sh
  scripts/com.tra.xauusd.newsbridge.plist.example
  config/
  data/news_events.json
  README.md
```

---

## Locked risk defaults

| Control | Value |
|---------|--------|
| Risk per trade | 0.5% equity |
| Max daily loss | 20% equity |
| Max open trades | 1 |
| Blackout | 30 min before/after high-impact |
| During blackout | no new trades; **hold** opens |
| Timeframes | M1 + M5 + M15 entries (configurable) + H1 bias |
| Max open | 1 across all entry TFs (shared magic) |
| Live orders | opt-in (`InpAllowLiveOrders`) |

---

## Real vs still stub

| Piece | Now | Still stub / next |
|-------|-----|-------------------|
| TrendPullback / Breakout / NewsMeanRev(off) | real | broker demo tuning |
| Orchestrator + TradeExecutor | real (orders opt-in) | trailing / partial TP |
| FF + Investing fetch/parse | real (retries, dual-source) | site HTML may break; Mac may reach Investing when CI cannot |
| NewsGate multi-event 30/30 | real | richer JSON library optional |
| Lot formula | broker tick-based | verify contract size on Mac MT5 |
| Demo validation criteria | open (§8 #10) | before Phase 4 |

Plan: project store `docs/xauusd-mt5-robot-plan.md`.
