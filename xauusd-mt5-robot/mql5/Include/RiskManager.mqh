//+------------------------------------------------------------------+
//| RiskManager.mqh — daily loss / open-trade / lot sizing (Phase 1) |
//| Locked: 0.5% risk/trade, 20% max daily loss, max 1 open trade    |
//| Open count is by symbol + magic span → shared across entry TFs   |
//+------------------------------------------------------------------+
#ifndef XAU_RISK_MANAGER_MQH
#define XAU_RISK_MANAGER_MQH

class RiskManager
  {
private:
   string m_symbol;
   double m_risk_pct;
   double m_max_daily_loss_pct;
   int    m_max_open;
   int    m_magic;
   int    m_magic_span; // count magic .. magic+span (strategy offsets)
   double m_day_start_equity;
   int    m_day_stamp;

   void RefreshDayAnchor()
     {
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      int stamp = dt.year * 10000 + dt.mon * 100 + dt.day;
      if(stamp != m_day_stamp)
        {
         m_day_stamp = stamp;
         m_day_start_equity = AccountInfoDouble(ACCOUNT_EQUITY);
         PrintFormat("RiskManager: new day anchor equity=%.2f", m_day_start_equity);
        }
     }

   bool MagicOwned(const int magic) const
     {
      return (magic >= m_magic && magic <= m_magic + m_magic_span);
     }

   int CountOpenTrades()
     {
      int count = 0;
      for(int i = PositionsTotal() - 1; i >= 0; --i)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != m_symbol)
            continue;
         int magic = (int)PositionGetInteger(POSITION_MAGIC);
         if(!MagicOwned(magic))
            continue;
         count++;
        }
      return count;
     }

public:
   void Init(const string symbol,
             const double risk_pct,
             const double max_daily_loss_pct,
             const int max_open,
             const int magic)
     {
      m_symbol = symbol;
      m_risk_pct = risk_pct;
      m_max_daily_loss_pct = max_daily_loss_pct;
      m_max_open = max_open;
      m_magic = magic;
      m_magic_span = 10;
      m_day_stamp = 0;
      m_day_start_equity = 0.0;
      RefreshDayAnchor();
     }

   bool AllowsNewTrade()
     {
      RefreshDayAnchor();

      if(CountOpenTrades() >= m_max_open)
         return false;

      if(m_day_start_equity <= 0.0)
         return false;

      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      double loss_pct = 100.0 * (m_day_start_equity - equity) / m_day_start_equity;
      if(loss_pct >= m_max_daily_loss_pct)
        {
         PrintFormat("RiskManager: daily loss %.2f%% >= max %.2f%% — kill new trades",
                     loss_pct, m_max_daily_loss_pct);
         return false;
        }
      return true;
     }

   // Lot from risk % and SL distance in points (broker tick value/size).
   double LotsForRisk(const string symbol, const double sl_points)
     {
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      double risk_money = equity * (m_risk_pct / 100.0);

      if(sl_points <= 0.0)
        {
         Print("RiskManager: LotsForRisk — invalid SL; returning 0");
         return 0.0;
        }

      double tick_value = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
      double tick_size  = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
      double point      = SymbolInfoDouble(symbol, SYMBOL_POINT);
      if(tick_value <= 0.0 || tick_size <= 0.0 || point <= 0.0)
        {
         Print("RiskManager: LotsForRisk — missing symbol specs; returning 0");
         return 0.0;
        }

      double money_per_lot = (sl_points * point / tick_size) * tick_value;
      if(money_per_lot <= 0.0)
         return 0.0;

      double lots = risk_money / money_per_lot;
      double min_lot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
      double max_lot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
      double step    = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
      if(step <= 0.0)
         step = 0.01;

      lots = MathFloor(lots / step) * step;
      if(lots < min_lot)
         lots = 0.0; // refuse undersized rather than oversize risk
      if(lots > max_lot)
         lots = max_lot;

      return lots;
     }
  };

#endif // XAU_RISK_MANAGER_MQH
