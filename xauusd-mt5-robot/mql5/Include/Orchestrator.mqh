//+------------------------------------------------------------------+
//| Orchestrator.mqh — strategy signal bus stub (Phase 0)            |
//| Conflict → FLAT; only one idea at a time                         |
//+------------------------------------------------------------------+
#ifndef XAU_ORCHESTRATOR_MQH
#define XAU_ORCHESTRATOR_MQH

enum SignalAction
  {
   SIGNAL_FLAT = 0,
   SIGNAL_BUY,
   SIGNAL_SELL
  };

struct ModuleSignal
  {
   SignalAction action;
   double       confidence;
   double       sl_points;
   string       name;
  };

struct SignalBundle
  {
   ModuleSignal trend;
   ModuleSignal breakout;
   ModuleSignal meanrev;
  };

struct TradeDecision
  {
   SignalAction action;
   double       confidence;
   double       sl_points;
   string       source;
  };

class Orchestrator
  {
public:
   void Init() {}

   TradeDecision Decide(const SignalBundle &bundle)
     {
      TradeDecision d;
      d.action = SIGNAL_FLAT;
      d.confidence = 0.0;
      d.sl_points = 0.0;
      d.source = "none";

      ModuleSignal list[3];
      list[0] = bundle.trend;
      list[1] = bundle.breakout;
      list[2] = bundle.meanrev;

      SignalAction seen = SIGNAL_FLAT;
      string source = "none";
      double conf = 0.0;
      double sl = 0.0;
      int directional = 0;

      for(int i = 0; i < 3; i++)
        {
         if(list[i].action == SIGNAL_FLAT)
            continue;
         directional++;
         if(seen == SIGNAL_FLAT)
           {
            seen = list[i].action;
            source = list[i].name;
            conf = list[i].confidence;
            sl = list[i].sl_points;
           }
         else if(seen != list[i].action)
           {
            // Conflict → FLAT (locked orchestrator rule)
            PrintFormat("Orchestrator: conflict %s vs %s → FLAT", source, list[i].name);
            return d;
           }
        }

      if(directional == 0)
         return d;

      d.action = seen;
      d.confidence = conf;
      d.sl_points = sl;
      d.source = source;
      return d;
     }
  };

#endif // XAU_ORCHESTRATOR_MQH
