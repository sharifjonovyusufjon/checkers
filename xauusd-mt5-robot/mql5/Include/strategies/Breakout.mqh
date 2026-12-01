//+------------------------------------------------------------------+
//| Breakout.mqh — N-bar / Asian-style range breakout (default ON)   |
//| Requires ATR expansion + tick-volume filter                      |
//+------------------------------------------------------------------+
#ifndef XAU_STRAT_BREAKOUT_MQH
#define XAU_STRAT_BREAKOUT_MQH

#include "../Orchestrator.mqh"
#include "../IndicatorUtil.mqh"

class SBreakout
  {
private:
   bool             m_enabled;
   ENUM_TIMEFRAMES  m_entry_tf;
   ENUM_TIMEFRAMES  m_bias_tf;
   int              m_range_bars;
   int              m_atr_period;
   int              m_vol_period;
   double           m_atr_expand;
   double           m_vol_expand;
   double           m_min_rr;
   int              m_h_atr;
   string           m_symbol;

   void ReleaseHandles()
     {
      if(m_h_atr != INVALID_HANDLE)
        {
         IndicatorRelease(m_h_atr);
         m_h_atr = INVALID_HANDLE;
        }
     }

   bool EnsureHandles(const string symbol)
     {
      if(m_symbol == symbol && m_h_atr != INVALID_HANDLE)
         return true;
      ReleaseHandles();
      m_symbol = symbol;
      m_h_atr = iATR(symbol, m_entry_tf, m_atr_period);
      return (m_h_atr != INVALID_HANDLE);
     }

   bool RangeHighLow(const string symbol, double &range_high, double &range_low)
     {
      range_high = -DBL_MAX;
      range_low  = DBL_MAX;
      // Completed bars only: shift 2 .. range_bars+1 (leave bar 1 as breakout bar).
      for(int i = 2; i <= m_range_bars + 1; i++)
        {
         double h = iHigh(symbol, m_entry_tf, i);
         double l = iLow(symbol, m_entry_tf, i);
         if(h <= 0.0 || l <= 0.0)
            return false;
         if(h > range_high) range_high = h;
         if(l < range_low)  range_low = l;
        }
      return (range_high > range_low && range_high < DBL_MAX && range_low > 0.0);
     }

   double AvgTickVolume(const string symbol, const int from_shift, const int count)
     {
      double sum = 0.0;
      int n = 0;
      for(int i = from_shift; i < from_shift + count; i++)
        {
         long v = iVolume(symbol, m_entry_tf, i);
         if(v < 0)
            continue;
         sum += (double)v;
         n++;
        }
      return (n > 0 ? sum / n : 0.0);
     }

   double AvgAtr(double &atr[], const int count)
     {
      double sum = 0.0;
      int n = MathMin(count, ArraySize(atr));
      for(int i = 0; i < n; i++)
         sum += atr[i];
      return (n > 0 ? sum / n : 0.0);
     }

public:
   SBreakout()
     {
      m_enabled = false;
      m_entry_tf = PERIOD_M15;
      m_bias_tf = PERIOD_H1;
      m_range_bars = 16;      // ~4h on M15; Init() scales per entry TF
      m_atr_period = 14;
      m_vol_period = 20;
      m_atr_expand = 1.10;
      m_vol_expand = 1.20;
      m_min_rr = 1.5;
      m_h_atr = INVALID_HANDLE;
      m_symbol = "";
     }

   ~SBreakout() { ReleaseHandles(); }

   void Init(const bool enabled, const ENUM_TIMEFRAMES entry_tf, const ENUM_TIMEFRAMES bias_tf)
     {
      m_enabled = enabled;
      m_entry_tf = entry_tf;
      m_bias_tf = bias_tf;
      m_range_bars = XauRangeBarsForTf(entry_tf); // keep ~4h window across M1/M5/M15
      ReleaseHandles();
     }

   ModuleSignal Evaluate(const string symbol)
     {
      ModuleSignal s;
      XauFlatSignal(s, "Breakout");
      s.comment = "XAU|Breakout|" + XauTfName(m_entry_tf);
      s.magic_offset = 2;

      if(!m_enabled)
         return s;
      if(!EnsureHandles(symbol))
        {
         Print("Breakout: ATR handle failed");
         return s;
        }

      double atr[];
      if(!XauCopyBuffer(m_h_atr, 0, 1, m_atr_period + 2, atr))
         return s;

      double range_high, range_low;
      if(!RangeHighLow(symbol, range_high, range_low))
         return s;

      double c1 = iClose(symbol, m_entry_tf, 1);
      double c2 = iClose(symbol, m_entry_tf, 2);
      if(c1 <= 0.0 || c2 <= 0.0 || atr[0] <= 0.0)
         return s;

      double atr_avg = AvgAtr(atr, m_atr_period);
      if(atr_avg <= 0.0 || atr[0] < atr_avg * m_atr_expand)
         return s; // no expansion

      long vol1 = iVolume(symbol, m_entry_tf, 1);
      double vol_avg = AvgTickVolume(symbol, 2, m_vol_period);
      if(vol_avg <= 0.0 || (double)vol1 < vol_avg * m_vol_expand)
         return s;

      SignalAction action = SIGNAL_FLAT;
      if(c2 <= range_high && c1 > range_high)
         action = SIGNAL_BUY;
      else if(c2 >= range_low && c1 < range_low)
         action = SIGNAL_SELL;
      else
         return s;

      double point = XauPoint(symbol);
      double buffer = MathMax(atr[0] * 0.1, point * 10.0);
      double sl_price = 0.0;
      double tp_price = 0.0;
      double sl_dist = 0.0;

      if(action == SIGNAL_BUY)
        {
         sl_price = range_low - buffer;
         sl_dist = c1 - sl_price;
         // Cap extreme SL width to 2.5 ATR for gold.
         if(sl_dist > atr[0] * 2.5)
           {
            sl_price = c1 - atr[0] * 2.5;
            sl_dist = c1 - sl_price;
           }
         if(sl_dist <= point * 5.0)
            return s;
         tp_price = c1 + sl_dist * m_min_rr;
        }
      else
        {
         sl_price = range_high + buffer;
         sl_dist = sl_price - c1;
         if(sl_dist > atr[0] * 2.5)
           {
            sl_price = c1 + atr[0] * 2.5;
            sl_dist = sl_price - c1;
           }
         if(sl_dist <= point * 5.0)
            return s;
         tp_price = c1 - sl_dist * m_min_rr;
        }

      s.action = action;
      s.entry_price = c1;
      s.sl_price = XauNormalizePrice(symbol, sl_price);
      s.tp_price = XauNormalizePrice(symbol, tp_price);
      s.sl_points = XauPriceToPoints(symbol, sl_dist);
      s.tp_points = XauPriceToPoints(symbol, sl_dist * m_min_rr);
      s.confidence = MathMin(1.0, (atr[0] / atr_avg) * 0.5 + ((double)vol1 / vol_avg) * 0.25);
      return s;
     }
  };

#endif
