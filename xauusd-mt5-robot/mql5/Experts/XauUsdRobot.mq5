//+------------------------------------------------------------------+
//| XauUsdRobot.mq5                                                  |
//| Phase 1 — strategy modules + gated order path                    |
//| Demo first. Live orders opt-in via InpAllowLiveOrders.           |
//+------------------------------------------------------------------+
#property copyright "tra"
#property version   "0.2.0"
#property description "XAUUSD EA Phase 1: TrendPullback + Breakout, gated execution"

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
input int    InpMaxOpenTrades       = 1;          // Max open trades
input int    InpBlackoutBeforeMin   = 30;         // News blackout before (min)
input int    InpBlackoutAfterMin    = 30;         // News blackout after (min)
input int    InpNewsStaleMin        = 10;         // News file stale threshold (min)
input string InpNewsFile            = "news_events.json"; // Common\\Files relative
input bool   InpEnableTrendPullback = true;       // S_TrendPullback
input bool   InpEnableBreakout      = true;       // S_Breakout
input bool   InpEnableNewsMeanRev   = false;      // S_NewsMeanRev (default OFF)
input bool   InpStopTrading         = false;      // Manual kill-switch
input bool   InpAllowLiveOrders     = false;      // Opt-in OrderSend (demo first)
input int    InpMagic               = 260501;     // Base magic (offsets +1/+2/+3)
input int    InpSlippagePoints      = 30;         // Max deviation points
input double InpMaxSpreadPoints     = 500;        // Max spread (gold-friendly default)
input ENUM_TIMEFRAMES InpEntryTF    = PERIOD_M15; // Entry timeframe
input ENUM_TIMEFRAMES InpBiasTF     = PERIOD_H1;  // Bias timeframe

RiskManager    g_risk;
NewsGate       g_news;
Orchestrator   g_orch;
TradeExecutor  g_exec;
STrendPullback g_trend;
SBreakout      g_breakout;
SNewsMeanRev   g_meanrev;

datetime g_last_bar = 0;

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

   g_trend.Init(InpEnableTrendPullback, InpEntryTF, InpBiasTF);
   g_breakout.Init(InpEnableBreakout, InpEntryTF, InpBiasTF);
   g_meanrev.Init(InpEnableNewsMeanRev, InpEntryTF, InpBiasTF);

   g_last_bar = 0;
   PrintFormat("XauUsdRobot Phase1 init | symbol=%s risk=%.2f%% dailyLoss=%.1f%% blackout=%d/%d liveOrders=%s",
               InpSymbol, InpRiskPercent, InpMaxDailyLossPercent,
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

   // Evaluate once per new entry-TF bar (closed-bar strategies use shift 1).
   if(!XauIsNewBar(InpSymbol, InpEntryTF, g_last_bar))
      return;

   // Risk gate: max 1 open + daily loss 20%.
   if(!g_risk.AllowsNewTrade())
      return;

   // News gate: fail-closed / blackout → no new trades; hold opens.
   NewsGateState news_state = g_news.Evaluate(TimeGMT());
   if(news_state != NEWS_ALLOW)
      return;

   SignalBundle signals;
   signals.trend    = g_trend.Evaluate(InpSymbol);
   signals.breakout = g_breakout.Evaluate(InpSymbol);
   signals.meanrev  = g_meanrev.Evaluate(InpSymbol);

   TradeDecision decision = g_orch.Decide(signals);
   if(decision.action == SIGNAL_FLAT)
      return;

   double lots = g_risk.LotsForRisk(InpSymbol, decision.sl_points);
   if(lots <= 0.0)
     {
      PrintFormat("XauUsdRobot: skip %s — lot sizing returned 0 (source=%s)",
                  decision.action == SIGNAL_BUY ? "BUY" : "SELL", decision.source);
      return;
     }

   PrintFormat("XauUsdRobot signal %s source=%s lots=%.2f sl=%.2f tp=%.2f conf=%.2f live=%s",
               decision.action == SIGNAL_BUY ? "BUY" : "SELL",
               decision.source, lots, decision.sl_price, decision.tp_price,
               decision.confidence,
               InpAllowLiveOrders ? "yes" : "no");

   if(!InpAllowLiveOrders)
     {
      Print("XauUsdRobot: InpAllowLiveOrders=false — signal logged only");
      return;
     }

   // Final gated execution (spread + RR re-check inside executor).
   g_exec.Execute(InpSymbol, decision, lots);
  }

//+------------------------------------------------------------------+
