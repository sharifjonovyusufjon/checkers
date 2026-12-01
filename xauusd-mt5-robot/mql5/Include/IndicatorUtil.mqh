//+------------------------------------------------------------------+
//| IndicatorUtil.mqh — shared iMA/iATR/iADX helpers (Phase 1)       |
//+------------------------------------------------------------------+
#ifndef XAU_INDICATOR_UTIL_MQH
#define XAU_INDICATOR_UTIL_MQH

bool XauCopyBuffer(const int handle, const int buf, const int start, const int count, double &out[])
  {
   if(handle == INVALID_HANDLE)
      return false;
   ArraySetAsSeries(out, true);
   return (CopyBuffer(handle, buf, start, count, out) == count);
  }

double XauPoint(const string symbol)
  {
   double p = SymbolInfoDouble(symbol, SYMBOL_POINT);
   return (p > 0.0 ? p : 0.01);
  }

int XauDigits(const string symbol)
  {
   return (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
  }

double XauNormalizePrice(const string symbol, const double price)
  {
   return NormalizeDouble(price, XauDigits(symbol));
  }

double XauPriceToPoints(const string symbol, const double price_distance)
  {
   double point = XauPoint(symbol);
   if(point <= 0.0)
      return 0.0;
   return price_distance / point;
  }

bool XauIsNewBar(const string symbol, const ENUM_TIMEFRAMES tf, datetime &last_bar_time)
  {
   datetime t = iTime(symbol, tf, 0);
   if(t == 0)
      return false;
   if(t == last_bar_time)
      return false;
   last_bar_time = t;
   return true;
  }

#endif // XAU_INDICATOR_UTIL_MQH
