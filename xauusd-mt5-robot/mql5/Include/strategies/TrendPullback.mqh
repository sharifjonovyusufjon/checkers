//+------------------------------------------------------------------+
//| TrendPullback.mqh — stub (default ON)                            |
//| Planned: H1 EMA bias + M15 pullback confirmation                 |
//+------------------------------------------------------------------+
#ifndef XAU_STRAT_TREND_PULLBACK_MQH
#define XAU_STRAT_TREND_PULLBACK_MQH

#include "../Orchestrator.mqh"

class STrendPullback
  {
private:
   bool             m_enabled;
   ENUM_TIMEFRAMES  m_entry_tf;
   ENUM_TIMEFRAMES  m_bias_tf;

public:
   void Init(const bool enabled, const ENUM_TIMEFRAMES entry_tf, const ENUM_TIMEFRAMES bias_tf)
     {
      m_enabled = enabled;
      m_entry_tf = entry_tf;
      m_bias_tf = bias_tf;
     }

   ModuleSignal Evaluate(const string symbol)
     {
      ModuleSignal s;
      s.action = SIGNAL_FLAT;
      s.confidence = 0.0;
      s.sl_points = 0.0;
      s.name = "TrendPullback";

      if(!m_enabled)
         return s;

      // Phase 1: implement H1 bias + M15 EMA pullback.
      // Scaffold always returns FLAT so no accidental entries.
      return s;
     }
  };

#endif
