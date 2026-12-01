//+------------------------------------------------------------------+
//| NewsMeanRev.mqh — post-spike mean reversion (default OFF)        |
//| Spike + exhaustion reclaim toward EMA; tight SL, modest TP       |
//+------------------------------------------------------------------+
#ifndef XAU_STRAT_NEWS_MEAN_REV_MQH
#define XAU_STRAT_NEWS_MEAN_REV_MQH

#include "../Orchestrator.mqh"
#include "../IndicatorUtil.mqh"

class SNewsMeanRev
  {
private:
   bool             m_enabled;
   ENUM_TIMEFRAMES  m_entry_tf;
   ENUM_TIMEFRAMES  m_bias_tf;
   int              m_ema_period;
   int              m_atr_period;
   double           m_spike_atr_mult;
   double           m_min_rr;
   int              m_h_ema;
   int              m_h_atr;
   string           m_symbol;

   void ReleaseHandles()
     {
      if(m_h_ema != INVALID_HANDLE) { IndicatorRelease(m_h_ema); m_h_ema = INVALID_HANDLE; }
      if(m_h_atr != INVALID_HANDLE) { IndicatorRelease(m_h_atr); m_h_atr = INVALID_HANDLE; }
     }

   bool EnsureHandles(const string symbol)
     {
      if(m_symbol == symbol && m_h_ema != INVALID_HANDLE && m_h_atr != INVALID_HANDLE)
         return true;
      ReleaseHandles();
      m_symbol = symbol;
      m_h_ema = iMA(symbol, m_entry_tf, m_ema_period, 0, MODE_EMA, PRICE_CLOSE);
      m_h_atr = iATR(symbol, m_entry_tf, m_atr_period);
      return (m_h_ema != INVALID_HANDLE && m_h_atr != INVALID_HANDLE);
     }

public:
   SNewsMeanRev()
     {
      m_enabled = false;
      m_entry_tf = PERIOD_M15;
      m_bias_tf = PERIOD_H1;
      m_ema_period = 21;
      m_atr_period = 14;
      m_spike_atr_mult = 1.8;
      m_min_rr = 1.5;
      m_h_ema = INVALID_HANDLE;
      m_h_atr = INVALID_HANDLE;
      m_symbol = "";
     }

   ~SNewsMeanRev() { ReleaseHandles(); }

   void Init(const bool enabled, const ENUM_TIMEFRAMES entry_tf, const ENUM_TIMEFRAMES bias_tf)
     {
      m_enabled = enabled;
      m_entry_tf = entry_tf;
      m_bias_tf = bias_tf;
      ReleaseHandles();
     }

   ModuleSignal Evaluate(const string symbol)
     {
      ModuleSignal s;
      XauFlatSignal(s, "NewsMeanRev");
      s.comment = "XAU|NewsMeanRev|" + XauTfName(m_entry_tf);
      s.magic_offset = 3;

      // Default OFF — only evaluates when explicitly enabled.
      if(!m_enabled)
         return s;
      if(!EnsureHandles(symbol))
        {
         Print("NewsMeanRev: indicator handles failed");
         return s;
        }

      double ema[], atr[];
      if(!XauCopyBuffer(m_h_ema, 0, 1, 4, ema)) return s;
      if(!XauCopyBuffer(m_h_atr, 0, 1, 3, atr)) return s;
      if(atr[0] <= 0.0)
         return s;

      // Bar 2 = spike candidate; bar 1 = exhaustion / reclaim.
      double o2 = iOpen(symbol, m_entry_tf, 2);
      double h2 = iHigh(symbol, m_entry_tf, 2);
      double l2 = iLow(symbol, m_entry_tf, 2);
      double c2 = iClose(symbol, m_entry_tf, 2);
      double o1 = iOpen(symbol, m_entry_tf, 1);
      double c1 = iClose(symbol, m_entry_tf, 1);
      if(o2 <= 0.0 || c2 <= 0.0 || o1 <= 0.0 || c1 <= 0.0)
         return s;

      double body2 = MathAbs(c2 - o2);
      if(body2 < atr[1] * m_spike_atr_mult)
         return s;

      SignalAction action = SIGNAL_FLAT;
      double spike_extreme = 0.0;

      // Bearish spike then bullish exhaustion → BUY toward EMA.
      if(c2 < o2 && c1 > o1 && c1 > ema[0] && c1 > ((h2 + l2) * 0.5))
        {
         action = SIGNAL_BUY;
         spike_extreme = l2;
        }
      // Bullish spike then bearish exhaustion → SELL toward EMA.
      else if(c2 > o2 && c1 < o1 && c1 < ema[0] && c1 < ((h2 + l2) * 0.5))
        {
         action = SIGNAL_SELL;
         spike_extreme = h2;
        }
      else
         return s;

      double point = XauPoint(symbol);
      double buffer = MathMax(atr[0] * 0.1, point * 10.0);
      double sl_price = 0.0;
      double tp_price = 0.0;
      double sl_dist = 0.0;

      if(action == SIGNAL_BUY)
        {
         sl_price = spike_extreme - buffer;
         sl_dist = c1 - sl_price;
         if(sl_dist <= point * 5.0)
            return s;
         // Prefer EMA mean as target if it yields >= min RR; else RR target.
         double ema_dist = ema[0] - c1;
         if(ema_dist >= sl_dist * m_min_rr)
            tp_price = ema[0];
         else
            tp_price = c1 + sl_dist * m_min_rr;
        }
      else
        {
         sl_price = spike_extreme + buffer;
         sl_dist = sl_price - c1;
         if(sl_dist <= point * 5.0)
            return s;
         double ema_dist = c1 - ema[0];
         if(ema_dist >= sl_dist * m_min_rr)
            tp_price = ema[0];
         else
            tp_price = c1 - sl_dist * m_min_rr;
        }

      s.action = action;
      s.entry_price = c1;
      s.sl_price = XauNormalizePrice(symbol, sl_price);
      s.tp_price = XauNormalizePrice(symbol, tp_price);
      s.sl_points = XauPriceToPoints(symbol, sl_dist);
      s.tp_points = XauPriceToPoints(symbol, MathAbs(tp_price - c1));
      s.confidence = MathMin(1.0, body2 / (atr[1] * 3.0));
      return s;
     }
  };

#endif
