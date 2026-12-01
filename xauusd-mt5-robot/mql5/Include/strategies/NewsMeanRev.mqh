//+------------------------------------------------------------------+
//| NewsMeanRev.mqh — stub (default OFF)                             |
//| Planned: post-news spike mean reversion after blackout           |
//+------------------------------------------------------------------+
#ifndef XAU_STRAT_NEWS_MEAN_REV_MQH
#define XAU_STRAT_NEWS_MEAN_REV_MQH

#include "../Orchestrator.mqh"

class SNewsMeanRev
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
      s.name = "NewsMeanRev";

      if(!m_enabled)
         return s;

      // Default OFF; Phase 1+ only after demo isolation.
      return s;
     }
  };

#endif
