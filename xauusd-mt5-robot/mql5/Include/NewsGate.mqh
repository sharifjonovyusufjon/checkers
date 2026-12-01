//+------------------------------------------------------------------+
//| NewsGate.mqh — fail-closed news blackout gate (Phase 0 stub)     |
//| Reads Common\\Files news_events.json; missing/stale → BLOCK      |
//+------------------------------------------------------------------+
#ifndef XAU_NEWS_GATE_MQH
#define XAU_NEWS_GATE_MQH

enum NewsGateState
  {
   NEWS_ALLOW = 0,
   NEWS_BLOCK_BLACKOUT,
   NEWS_BLOCK_STALE,
   NEWS_BLOCK_UNKNOWN,
   NEWS_BLOCK_MISSING
  };

class NewsGate
  {
private:
   string m_file;
   int    m_before_min;
   int    m_after_min;
   int    m_stale_min;

   // Minimal JSON helpers (scaffold). Full parser comes later.
   bool ReadFileText(string &out_text)
     {
      out_text = "";
      int h = FileOpen(m_file, FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
      if(h == INVALID_HANDLE)
         return false;
      while(!FileIsEnding(h))
         out_text += FileReadString(h);
      FileClose(h);
      return (StringLen(out_text) > 0);
     }

   bool ExtractJsonString(const string text, const string key, string &value)
     {
      string pattern = "\"" + key + "\"";
      int pos = StringFind(text, pattern);
      if(pos < 0)
         return false;
      int colon = StringFind(text, ":", pos);
      if(colon < 0)
         return false;
      int q1 = StringFind(text, "\"", colon + 1);
      if(q1 < 0)
         return false;
      int q2 = StringFind(text, "\"", q1 + 1);
      if(q2 < 0)
         return false;
      value = StringSubstr(text, q1 + 1, q2 - q1 - 1);
      return true;
     }

   // Parse ISO-ish UTC "YYYY-MM-DDTHH:MM:SSZ" → seconds since 1970 (approx via StructToTime).
   datetime ParseUtcIso(const string iso)
     {
      if(StringLen(iso) < 19)
         return 0;
      MqlDateTime dt;
      dt.year = (int)StringToInteger(StringSubstr(iso, 0, 4));
      dt.mon  = (int)StringToInteger(StringSubstr(iso, 5, 2));
      dt.day  = (int)StringToInteger(StringSubstr(iso, 8, 2));
      dt.hour = (int)StringToInteger(StringSubstr(iso, 11, 2));
      dt.min  = (int)StringToInteger(StringSubstr(iso, 14, 2));
      dt.sec  = (int)StringToInteger(StringSubstr(iso, 17, 2));
      return StructToTime(dt);
     }

   bool InBlackoutWindow(const string text, const datetime now_gmt)
     {
      // Scaffold: if any "impact":"high" event time is within blackout, block.
      // Full multi-event walk comes in Phase 2.
      string impact;
      if(!ExtractJsonString(text, "impact", impact))
         return false;
      StringToLower(impact);
      if(impact != "high")
         return false;

      string time_utc;
      if(!ExtractJsonString(text, "time_utc", time_utc))
         return false;

      datetime evt = ParseUtcIso(time_utc);
      if(evt == 0)
         return true; // unparseable high-impact → fail-closed blackout

      int before_sec = m_before_min * 60;
      int after_sec  = m_after_min * 60;
      if(now_gmt >= evt - before_sec && now_gmt <= evt + after_sec)
         return true;
      return false;
     }

public:
   void Init(const string file,
             const int before_min,
             const int after_min,
             const int stale_min)
     {
      m_file = file;
      m_before_min = before_min;
      m_after_min = after_min;
      m_stale_min = stale_min;
     }

   // Fail-closed: missing, bad status, stale heartbeat → do not allow new trades.
   // Blackout: block new trades; caller holds open positions (no close here).
   NewsGateState Evaluate(const datetime now_gmt)
     {
      string text;
      if(!ReadFileText(text))
        {
         Print("NewsGate: missing news file — FAIL CLOSED");
         return NEWS_BLOCK_MISSING;
        }

      string status;
      if(!ExtractJsonString(text, "status", status))
        {
         Print("NewsGate: no status field — FAIL CLOSED");
         return NEWS_BLOCK_UNKNOWN;
        }
      StringToLower(status);
      if(status != "ok")
        {
         PrintFormat("NewsGate: status=%s — FAIL CLOSED", status);
         return NEWS_BLOCK_UNKNOWN;
        }

      string heartbeat;
      if(!ExtractJsonString(text, "heartbeat_utc", heartbeat))
        {
         Print("NewsGate: no heartbeat — FAIL CLOSED");
         return NEWS_BLOCK_STALE;
        }

      datetime hb = ParseUtcIso(heartbeat);
      if(hb == 0)
        {
         Print("NewsGate: bad heartbeat — FAIL CLOSED");
         return NEWS_BLOCK_STALE;
        }

      int age_sec = (int)(now_gmt - hb);
      if(age_sec > m_stale_min * 60 || age_sec < -120)
        {
         PrintFormat("NewsGate: stale heartbeat age=%ds — FAIL CLOSED", age_sec);
         return NEWS_BLOCK_STALE;
        }

      if(InBlackoutWindow(text, now_gmt))
        {
         Print("NewsGate: blackout active — no new trades (hold open)");
         return NEWS_BLOCK_BLACKOUT;
        }

      return NEWS_ALLOW;
     }
  };

#endif // XAU_NEWS_GATE_MQH
