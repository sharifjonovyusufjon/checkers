//+------------------------------------------------------------------+
//| TrendPullback.mqh — H1 EMA bias + M15 pullback (default ON)      |
//| ATR SL, TP at RR >= 1.5; ADX chop filter                         |
//+------------------------------------------------------------------+
#ifndef XAU_STRAT_TREND_PULLBACK_MQH
#define XAU_STRAT_TREND_PULLBACK_MQH

#include "../Orchestrator.mqh"
#include "../IndicatorUtil.mqh"

class STrendPullback
  {
private:
   bool             m_enabled;
   ENUM_TIMEFRAMES  m_entry_tf;
   ENUM_TIMEFRAMES  m_bias_tf;
   int              m_ema_bias_fast;
   int              m_ema_bias_slow;
   int              m_ema_entry;
   int              m_atr_period;
   int              m_adx_period;
   double           m_adx_min;
   double           m_atr_sl_mult;
   double           m_min_rr;
   int              m_h_ema_fast;
   int              m_h_ema_slow;
   int              m_h_ema_entry;
   int              m_h_atr;
   int              m_h_adx;
   string           m_symbol;

   void ReleaseHandles()
     {
      if(m_h_ema_fast != INVALID_HANDLE)  { IndicatorRelease(m_h_ema_fast);  m_h_ema_fast = INVALID_HANDLE; }
      if(m_h_ema_slow != INVALID_HANDLE)  { IndicatorRelease(m_h_ema_slow);  m_h_ema_slow = INVALID_HANDLE; }
      if(m_h_ema_entry != INVALID_HANDLE) { IndicatorRelease(m_h_ema_entry); m_h_ema_entry = INVALID_HANDLE; }
      if(m_h_atr != INVALID_HANDLE)       { IndicatorRelease(m_h_atr);       m_h_atr = INVALID_HANDLE; }
      if(m_h_adx != INVALID_HANDLE)       { IndicatorRelease(m_h_adx);       m_h_adx = INVALID_HANDLE; }
     }

   bool EnsureHandles(const string symbol)
     {
      if(m_symbol == symbol &&
         m_h_ema_fast != INVALID_HANDLE &&
         m_h_ema_slow != INVALID_HANDLE &&
         m_h_ema_entry != INVALID_HANDLE &&
         m_h_atr != INVALID_HANDLE &&
         m_h_adx != INVALID_HANDLE)
         return true;

      ReleaseHandles();
      m_symbol = symbol;
      m_h_ema_fast  = iMA(symbol, m_bias_tf,  m_ema_bias_fast, 0, MODE_EMA, PRICE_CLOSE);
      m_h_ema_slow  = iMA(symbol, m_bias_tf,  m_ema_bias_slow, 0, MODE_EMA, PRICE_CLOSE);
      m_h_ema_entry = iMA(symbol, m_entry_tf, m_ema_entry,     0, MODE_EMA, PRICE_CLOSE);
      m_h_atr       = iATR(symbol, m_entry_tf, m_atr_period);
      m_h_adx       = iADX(symbol, m_bias_tf,  m_adx_period);
      return (m_h_ema_fast != INVALID_HANDLE &&
              m_h_ema_slow != INVALID_HANDLE &&
              m_h_ema_entry != INVALID_HANDLE &&
              m_h_atr != INVALID_HANDLE &&
              m_h_adx != INVALID_HANDLE);
     }

public:
   STrendPullback()
     {
      m_enabled = false;
      m_entry_tf = PERIOD_M15;
      m_bias_tf = PERIOD_H1;
      m_ema_bias_fast = 50;
      m_ema_bias_slow = 200;
      m_ema_entry = 21;
      m_atr_period = 14;
      m_adx_period = 14;
      m_adx_min = 18.0;
      m_atr_sl_mult = 1.5;
      m_min_rr = 1.5;
      m_h_ema_fast = INVALID_HANDLE;
      m_h_ema_slow = INVALID_HANDLE;
      m_h_ema_entry = INVALID_HANDLE;
      m_h_atr = INVALID_HANDLE;
      m_h_adx = INVALID_HANDLE;
      m_symbol = "";
     }

   ~STrendPullback() { ReleaseHandles(); }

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
      XauFlatSignal(s, "TrendPullback");
      s.comment = "XAU|TrendPullback|" + XauTfName(m_entry_tf);
      s.magic_offset = 1;

      if(!m_enabled)
         return s;
      if(!EnsureHandles(symbol))
        {
         Print("TrendPullback: indicator handles failed");
         return s;
        }

      double ema_fast[], ema_slow[], ema_e[], atr[], adx[];
      if(!XauCopyBuffer(m_h_ema_fast,  0, 1, 3, ema_fast))  return s;
      if(!XauCopyBuffer(m_h_ema_slow,  0, 1, 3, ema_slow))  return s;
      if(!XauCopyBuffer(m_h_ema_entry, 0, 1, 4, ema_e))     return s;
      if(!XauCopyBuffer(m_h_atr,       0, 1, 3, atr))       return s;
      if(!XauCopyBuffer(m_h_adx,       0, 1, 2, adx))       return s;

      if(adx[0] < m_adx_min)
         return s; // chop / flat filter

      double h1_close = iClose(symbol, m_bias_tf, 1);
      if(h1_close <= 0.0)
         return s;

      SignalAction bias = SIGNAL_FLAT;
      if(ema_fast[0] > ema_slow[0] && h1_close > ema_fast[0])
         bias = SIGNAL_BUY;
      else if(ema_fast[0] < ema_slow[0] && h1_close < ema_fast[0])
         bias = SIGNAL_SELL;
      else
         return s;

      double o1 = iOpen(symbol, m_entry_tf, 1);
      double h1 = iHigh(symbol, m_entry_tf, 1);
      double l1 = iLow(symbol, m_entry_tf, 1);
      double c1 = iClose(symbol, m_entry_tf, 1);
      double l2 = iLow(symbol, m_entry_tf, 2);
      double h2 = iHigh(symbol, m_entry_tf, 2);
      if(o1 <= 0.0 || c1 <= 0.0 || atr[0] <= 0.0)
         return s;

      double point = XauPoint(symbol);
      double touch_tol = MathMax(atr[0] * 0.15, point * 10.0);
      double sl_dist = atr[0] * m_atr_sl_mult;
      double tp_dist = sl_dist * m_min_rr;

      // Pullback: prior bar tagged EMA; confirm candle closes back with trend.
      if(bias == SIGNAL_BUY)
        {
         bool touched = (l2 <= ema_e[1] + touch_tol) || (l1 <= ema_e[0] + touch_tol);
         bool confirm = (c1 > o1) && (c1 > ema_e[0]) && (c1 > h2 || c1 > ema_e[0] + touch_tol * 0.5);
         if(!(touched && confirm))
            return s;

         s.action = SIGNAL_BUY;
         s.entry_price = c1;
         s.sl_price = XauNormalizePrice(symbol, c1 - sl_dist);
         s.tp_price = XauNormalizePrice(symbol, c1 + tp_dist);
        }
      else
        {
         bool touched = (h2 >= ema_e[1] - touch_tol) || (h1 >= ema_e[0] - touch_tol);
         bool confirm = (c1 < o1) && (c1 < ema_e[0]) && (c1 < l2 || c1 < ema_e[0] - touch_tol * 0.5);
         if(!(touched && confirm))
            return s;

         s.action = SIGNAL_SELL;
         s.entry_price = c1;
         s.sl_price = XauNormalizePrice(symbol, c1 + sl_dist);
         s.tp_price = XauNormalizePrice(symbol, c1 - tp_dist);
        }

      s.sl_points = XauPriceToPoints(symbol, sl_dist);
      s.tp_points = XauPriceToPoints(symbol, tp_dist);
      s.confidence = MathMin(1.0, adx[0] / 40.0);
      return s;
     }
  };

#endif
