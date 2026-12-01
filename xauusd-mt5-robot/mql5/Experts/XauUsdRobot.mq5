//+------------------------------------------------------------------+
//| XauUsdRobot.mq5                                                  |
//| Phase 1 — strategy modules + gated order path                    |
//| Multi entry TF: M1 / M5 / M15 (shared magic → max 1 open)         |
//| Demo first. Live orders opt-in via InpAllowLiveOrders.           |
//+------------------------------------------------------------------+
#property copyright "tra"
#property version   "0.3.2"
#property description "XAUUSD EA: TrendPullback + Breakout on M1/M5/M15; news blackout optional (fail-open)"

#include "../Include/RiskManager.mqh"
#include "../Include/NewsGate.mqh"
#include "../Include/Orchestrator.mqh"
#include "../Include/TradeExecutor.mqh"
#include "../Include/IndicatorUtil.mqh"
#include "../Include/strategies/TrendPullback.mqh"
#include "../Include/strategies/Breakout.mqh"
#include "../Include/strategies/NewsMeanRev.mqh"

//--- locked / safe inputs
input string InpSymbol              = "XAUUSD";   // Trading symbol (broker suffix OK)
input double InpRiskPercent         = 0.5;        // Risk % equity per trade
input double InpMaxDailyLossPercent = 20.0;       // Max daily loss % equity
input int    InpMaxOpenTrades       = 1;          // Max open trades (shared across entry TFs)
input int    InpBlackoutBeforeMin   = 30;         // News blackout before (min)
input int    InpBlackoutAfterMin    = 30;         // News blackout after (min)
input int    InpNewsStaleMin        = 10;         // News file stale threshold (min)
input string InpNewsFile            = "news_events.json"; // Common\\Files relative
input bool   InpEnableTrendPullback = true;       // S_TrendPullback
input bool   InpEnableBreakout      = true;       // S_Breakout
input bool   InpEnableNewsMeanRev   = false;      // S_NewsMeanRev (default OFF)
input bool   InpStopTrading         = false;      // Manual kill-switch
input bool   InpAllowLiveOrders     = false;      // Opt-in OrderSend (demo first)
input int    InpMagic               = 260501;     // Base magic (offsets +1/+2/+3; shared across TFs)
input int    InpSlippagePoints      = 30;         // Max deviation points
input double InpMaxSpreadPoints     = 500;        // Max spread (gold-friendly default)
input bool   InpUseEntryM1          = true;       // Evaluate M1 entries
input bool   InpUseEntryM5          = true;       // Evaluate M5 entries
input bool   InpUseEntryM15         = true;       // Evaluate M15 entries
input ENUM_TIMEFRAMES InpBiasTF     = PERIOD_H1;  // Bias timeframe (H1)

#define XAU_ENTRY_TF_SLOTS 3

RiskManager    g_risk;
NewsGate       g_news;
Orchestrator   g_orch;
TradeExecutor  g_exec;

struct EntryTfSlot
  {
   bool             enabled;
   ENUM_TIMEFRAMES  tf;
   datetime         last_bar;
   STrendPullback   trend;
   SBreakout        breakout;
   SNewsMeanRev     meanrev;
  };

EntryTfSlot g_slots[XAU_ENTRY_TF_SLOTS];

string EntryTfListString()
  {
   string parts = "";
   for(int i = 0; i < XAU_ENTRY_TF_SLOTS; i++)
     {
      if(!g_slots[i].enabled)
         continue;
      if(StringLen(parts) > 0)
         parts += ",";
      parts += XauTfName(g_slots[i].tf);
     }
   if(StringLen(parts) == 0)
      return "none";
   return parts;
  }

void InitEntrySlots()
  {
   // Higher TF first when several bars close on the same tick.
   g_slots[0].tf = PERIOD_M15;
   g_slots[0].enabled = InpUseEntryM15;
   g_slots[1].tf = PERIOD_M5;
   g_slots[1].enabled = InpUseEntryM5;
   g_slots[2].tf = PERIOD_M1;
   g_slots[2].enabled = InpUseEntryM1;

   // Safety: if operator disables all three, keep M15 so the EA still runs.
   if(!g_slots[0].enabled && !g_slots[1].enabled && !g_slots[2].enabled)
     {
      g_slots[0].enabled = true;
      Print("XauUsdRobot: all entry TFs off — falling back to M15");
     }

   for(int i = 0; i < XAU_ENTRY_TF_SLOTS; i++)
     {
      g_slots[i].last_bar = 0;
      g_slots[i].trend.Init(InpEnableTrendPullback && g_slots[i].enabled, g_slots[i].tf, InpBiasTF);
      g_slots[i].breakout.Init(InpEnableBreakout && g_slots[i].enabled, g_slots[i].tf, InpBiasTF);
      g_slots[i].meanrev.Init(InpEnableNewsMeanRev && g_slots[i].enabled, g_slots[i].tf, InpBiasTF);
     }
  }

// Evaluate one entry TF after its bar closes. Returns true if an order was sent
// (or a live signal was consumed) so callers stop scanning other TFs.
bool ProcessEntryTf(EntryTfSlot &slot)
  {
   if(!slot.enabled)
      return false;
   if(!XauIsNewBar(InpSymbol, slot.tf, slot.last_bar))
      return false;

   // Shared risk gate: same magic span across all entry TFs / chart instances.
   if(!g_risk.AllowsNewTrade())
      return false;

   NewsGateState news_state = g_news.Evaluate(TimeGMT());
   if(news_state != NEWS_ALLOW)
      return false;

   SignalBundle signals;
   signals.trend    = slot.trend.Evaluate(InpSymbol);
   signals.breakout = slot.breakout.Evaluate(InpSymbol);
   signals.meanrev  = slot.meanrev.Evaluate(InpSymbol);

   TradeDecision decision = g_orch.Decide(signals);
   if(decision.action == SIGNAL_FLAT)
      return false;

   double lots = g_risk.LotsForRisk(InpSymbol, decision.sl_points);
   if(lots <= 0.0)
     {
      PrintFormat("XauUsdRobot: skip %s tf=%s — lot sizing returned 0 (source=%s)",
                  decision.action == SIGNAL_BUY ? "BUY" : "SELL",
                  XauTfName(slot.tf), decision.source);
      return false;
     }

   PrintFormat("XauUsdRobot signal %s tf=%s source=%s lots=%.2f sl=%.2f tp=%.2f conf=%.2f live=%s",
               decision.action == SIGNAL_BUY ? "BUY" : "SELL",
               XauTfName(slot.tf),
               decision.source, lots, decision.sl_price, decision.tp_price,
               decision.confidence,
               InpAllowLiveOrders ? "yes" : "no");

   if(!InpAllowLiveOrders)
     {
      PrintFormat("XauUsdRobot: InpAllowLiveOrders=false — signal logged only (tf=%s)",
                  XauTfName(slot.tf));
      return true; // consume this bar's signal; do not also fire lower TFs
     }

   // Final gated execution (spread + RR re-check inside executor).
   bool opened = g_exec.Execute(InpSymbol, decision, lots);
   return opened;
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   if(StringLen(InpSymbol) == 0)
     {
      Print("XauUsdRobot: empty symbol — init fail");
      return(INIT_PARAMETERS_INCORRECT);
     }

   if(!SymbolSelect(InpSymbol, true))
      PrintFormat("XauUsdRobot: SymbolSelect(%s) failed — check Market Watch name", InpSymbol);

   g_risk.Init(InpSymbol, InpRiskPercent, InpMaxDailyLossPercent, InpMaxOpenTrades, InpMagic);
   g_news.Init(InpNewsFile, InpBlackoutBeforeMin, InpBlackoutAfterMin, InpNewsStaleMin);
   g_orch.Init();
   g_exec.Init(InpMagic, InpSlippagePoints, InpMaxSpreadPoints);

   InitEntrySlots();

   PrintFormat("XauUsdRobot paths | common=%s data=%s",
               TerminalInfoString(TERMINAL_COMMONDATA_PATH),
               TerminalInfoString(TERMINAL_DATA_PATH));

   PrintFormat("XauUsdRobot Phase1 multi-TF init | symbol=%s entryTFs=%s bias=%s risk=%.2f%% dailyLoss=%.1f%% maxOpen=%d magic=%d blackout=%d/%d newsGate=fail-open liveOrders=%s",
               InpSymbol, EntryTfListString(), XauTfName(InpBiasTF),
               InpRiskPercent, InpMaxDailyLossPercent, InpMaxOpenTrades, InpMagic,
               InpBlackoutBeforeMin, InpBlackoutAfterMin,
               InpAllowLiveOrders ? "ON" : "OFF");
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   Print("XauUsdRobot deinit reason=", reason);
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   if(InpStopTrading)
     {
      static datetime last_stop_log = 0;
      if(TimeCurrent() - last_stop_log >= 60)
        {
         Print("XauUsdRobot: STOP_TRADING — no new trades (open positions held)");
         last_stop_log = TimeCurrent();
        }
      return;
     }

   // Scan enabled entry TFs (M15→M5→M1). First actionable signal wins;
   // RiskManager max-open (same magic) blocks any further entries.
   for(int i = 0; i < XAU_ENTRY_TF_SLOTS; i++)
     {
      if(ProcessEntryTf(g_slots[i]))
         break;
     }
  }

//+------------------------------------------------------------------+
