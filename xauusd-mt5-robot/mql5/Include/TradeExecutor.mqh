//+------------------------------------------------------------------+
//| TradeExecutor.mqh — gated market entry with SL/TP (Phase 1)      |
//| Requires RiskManager + NewsGate already passed by caller         |
//+------------------------------------------------------------------+
#ifndef XAU_TRADE_EXECUTOR_MQH
#define XAU_TRADE_EXECUTOR_MQH

#include <Trade/Trade.mqh>
#include "Orchestrator.mqh"
#include "IndicatorUtil.mqh"

class TradeExecutor
  {
private:
   CTrade  m_trade;
   int     m_base_magic;
   int     m_slippage_points;
   double  m_max_spread_points;

public:
   void Init(const int base_magic, const int slippage_points, const double max_spread_points)
     {
      m_base_magic = base_magic;
      m_slippage_points = slippage_points;
      m_max_spread_points = max_spread_points;
      m_trade.SetExpertMagicNumber(base_magic);
      m_trade.SetDeviationInPoints(slippage_points);
     }

   bool SpreadOk(const string symbol) const
     {
      double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
      double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
      double point = XauPoint(symbol);
      if(ask <= 0.0 || bid <= 0.0 || point <= 0.0)
         return false;
      double spread_pts = (ask - bid) / point;
      if(spread_pts > m_max_spread_points)
        {
         PrintFormat("TradeExecutor: spread %.1f > max %.1f — skip", spread_pts, m_max_spread_points);
         return false;
        }
      return true;
     }

   // Caller must have already checked: !stop, Risk.AllowsNewTrade, News ALLOW, lots>0.
   bool Execute(const string symbol, const TradeDecision &decision, const double lots)
     {
      if(decision.action == SIGNAL_FLAT)
         return false;
      if(lots <= 0.0)
        {
         Print("TradeExecutor: lots<=0 — refuse");
         return false;
        }
      if(decision.sl_price <= 0.0 || decision.tp_price <= 0.0)
        {
         Print("TradeExecutor: missing SL/TP — refuse");
         return false;
        }
      if(!SpreadOk(symbol))
         return false;

      // Sanity: RR from prices should be >= ~1.4 (allow float noise under 1.5).
      double entry = (decision.action == SIGNAL_BUY)
                     ? SymbolInfoDouble(symbol, SYMBOL_ASK)
                     : SymbolInfoDouble(symbol, SYMBOL_BID);
      if(entry <= 0.0)
         return false;

      double risk = MathAbs(entry - decision.sl_price);
      double reward = MathAbs(decision.tp_price - entry);
      if(risk <= 0.0 || reward / risk < 1.4)
        {
         PrintFormat("TradeExecutor: RR too low (reward/risk=%.2f) — refuse",
                     (risk > 0.0 ? reward / risk : 0.0));
         return false;
        }

      int magic = m_base_magic + decision.magic_offset;
      m_trade.SetExpertMagicNumber(magic);
      m_trade.SetTypeFillingBySymbol(symbol);

      string comment = decision.comment;
      if(StringLen(comment) == 0)
         comment = "XAU|" + decision.source;

      bool ok = false;
      if(decision.action == SIGNAL_BUY)
        {
         ok = m_trade.Buy(lots, symbol,
                          0.0,
                          XauNormalizePrice(symbol, decision.sl_price),
                          XauNormalizePrice(symbol, decision.tp_price),
                          comment);
        }
      else if(decision.action == SIGNAL_SELL)
        {
         ok = m_trade.Sell(lots, symbol,
                           0.0,
                           XauNormalizePrice(symbol, decision.sl_price),
                           XauNormalizePrice(symbol, decision.tp_price),
                           comment);
        }

      if(!ok)
        {
         PrintFormat("TradeExecutor: order failed retcode=%u %s source=%s",
                     m_trade.ResultRetcode(), m_trade.ResultRetcodeDescription(), decision.source);
         return false;
        }

      PrintFormat("TradeExecutor: opened %s lots=%.2f magic=%d comment=%s order=%s",
                  decision.action == SIGNAL_BUY ? "BUY" : "SELL",
                  lots, magic, comment, IntegerToString((long)m_trade.ResultOrder()));
      return true;
     }
  };

#endif // XAU_TRADE_EXECUTOR_MQH
