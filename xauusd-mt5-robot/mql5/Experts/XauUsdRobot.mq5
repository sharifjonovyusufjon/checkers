//+------------------------------------------------------------------+
//| XauUsdRobot.mq5                                                  |
//| Scaffold EA — Phase 0. No live trading until strategies/risk     |
//| are implemented and demo-validated.                              |
//+------------------------------------------------------------------+
#property copyright "tra"
#property version   "0.1.0"
#property description "XAUUSD scaffold EA (safe defaults, no live logic yet)"

#include "../Include/RiskManager.mqh"
#include "../Include/NewsGate.mqh"
#include "../Include/Orchestrator.mqh"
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
input int    InpMagic               = 260501;     // Magic number
input ENUM_TIMEFRAMES InpEntryTF    = PERIOD_M15; // Entry timeframe
input ENUM_TIMEFRAMES InpBiasTF     = PERIOD_H1;  // Bias timeframe

RiskManager   g_risk;
NewsGate      g_news;
Orchestrator  g_orch;
STrendPullback g_trend;
SBreakout      g_breakout;
SNewsMeanRev   g_meanrev;

bool g_armed = false; // scaffold: never sends orders

//+------------------------------------------------------------------+
int OnInit()
  {
   if(StringLen(InpSymbol) == 0)
     {
      Print("XauUsdRobot: empty symbol — init fail");
      return(INIT_PARAMETERS_INCORRECT);
     }

   g_risk.Init(InpSymbol, InpRiskPercent, InpMaxDailyLossPercent, InpMaxOpenTrades, InpMagic);
   g_news.Init(InpNewsFile, InpBlackoutBeforeMin, InpBlackoutAfterMin, InpNewsStaleMin);
   g_orch.Init();

   g_trend.Init(InpEnableTrendPullback, InpEntryTF, InpBiasTF);
   g_breakout.Init(InpEnableBreakout, InpEntryTF, InpBiasTF);
   g_meanrev.Init(InpEnableNewsMeanRev, InpEntryTF, InpBiasTF);

   g_armed = false; // Phase 0: explicit — no OrderSend
   PrintFormat("XauUsdRobot scaffold init | symbol=%s risk=%.2f%% dailyLoss=%.1f%% blackout=%d/%d armed=%s",
               InpSymbol, InpRiskPercent, InpMaxDailyLossPercent,
               InpBlackoutBeforeMin, InpBlackoutAfterMin,
               g_armed ? "true" : "false");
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
   // Scaffold tick path: evaluate gates only; never place orders.
   if(InpStopTrading)
     {
      static datetime last_stop_log = 0;
      if(TimeCurrent() - last_stop_log >= 60)
        {
         Print("XauUsdRobot: STOP_TRADING input active — no new trades");
         last_stop_log = TimeCurrent();
        }
      return;
     }

   if(!g_risk.AllowsNewTrade())
      return;

   NewsGateState news_state = g_news.Evaluate(TimeGMT());
   if(news_state != NEWS_ALLOW)
     {
      // Fail-closed / blackout: no new trades; hold open positions (do nothing).
      return;
     }

   SignalBundle signals;
   signals.trend   = g_trend.Evaluate(InpSymbol);
   signals.breakout= g_breakout.Evaluate(InpSymbol);
   signals.meanrev = g_meanrev.Evaluate(InpSymbol);

   TradeDecision decision = g_orch.Decide(signals);
   if(decision.action == SIGNAL_FLAT)
      return;

   double lots = g_risk.LotsForRisk(InpSymbol, decision.sl_points);
   // Phase 0: log only — never OrderSend
   PrintFormat("XauUsdRobot STUB decision %s lots=%.2f (not executed)",
               decision.action == SIGNAL_BUY ? "BUY" : "SELL", lots);
  }

//+------------------------------------------------------------------+
