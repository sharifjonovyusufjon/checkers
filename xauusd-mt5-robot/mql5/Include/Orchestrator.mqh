//+------------------------------------------------------------------+
//| Orchestrator.mqh — strategy signal bus (Phase 1)                 |
//| ON strategies vote; conflict → FLAT; single idea                 |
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
   double       tp_points;
   double       entry_price;
   double       sl_price;
   double       tp_price;
   string       name;
   string       comment;
   int          magic_offset;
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
   double       tp_points;
   double       entry_price;
   double       sl_price;
   double       tp_price;
   string       source;
   string       comment;
   int          magic_offset;
  };

void XauFlatSignal(ModuleSignal &s, const string name)
  {
   s.action = SIGNAL_FLAT;
   s.confidence = 0.0;
   s.sl_points = 0.0;
   s.tp_points = 0.0;
   s.entry_price = 0.0;
   s.sl_price = 0.0;
   s.tp_price = 0.0;
   s.name = name;
   s.comment = "";
   s.magic_offset = 0;
  }

class Orchestrator
  {
public:
   void Init() {}

   // Collect directional votes from enabled modules (disabled modules return FLAT).
   // Same direction → take highest confidence; opposite → FLAT.
   TradeDecision Decide(const SignalBundle &bundle)
     {
      TradeDecision d;
      d.action = SIGNAL_FLAT;
      d.confidence = 0.0;
      d.sl_points = 0.0;
      d.tp_points = 0.0;
      d.entry_price = 0.0;
      d.sl_price = 0.0;
      d.tp_price = 0.0;
      d.source = "none";
      d.comment = "";
      d.magic_offset = 0;

      ModuleSignal list[3];
      list[0] = bundle.trend;
      list[1] = bundle.breakout;
      list[2] = bundle.meanrev;

      SignalAction seen = SIGNAL_FLAT;
      ModuleSignal best;
      XauFlatSignal(best, "none");
      int directional = 0;

      for(int i = 0; i < 3; i++)
        {
         if(list[i].action == SIGNAL_FLAT)
            continue;
         directional++;
         if(seen == SIGNAL_FLAT)
           {
            seen = list[i].action;
            best = list[i];
           }
         else if(seen != list[i].action)
           {
            PrintFormat("Orchestrator: conflict %s vs %s → FLAT", best.name, list[i].name);
            return d;
           }
         else if(list[i].confidence > best.confidence)
           {
            best = list[i];
           }
        }

      if(directional == 0)
         return d;

      d.action = best.action;
      d.confidence = best.confidence;
      d.sl_points = best.sl_points;
      d.tp_points = best.tp_points;
      d.entry_price = best.entry_price;
      d.sl_price = best.sl_price;
      d.tp_price = best.tp_price;
      d.source = best.name;
      d.comment = best.comment;
      d.magic_offset = best.magic_offset;
      return d;
     }
  };

#endif // XAU_ORCHESTRATOR_MQH
