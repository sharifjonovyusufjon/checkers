//+------------------------------------------------------------------+
//| NewsGate.mqh — optional news blackout gate (fail-open)           |
//| News is NOT required to trade. Missing/stale/unknown → ALLOW.    |
//| Only confirmed timed high-impact events create a 30/30 blackout. |
//| Blackout: no new trades; caller holds open positions             |
//+------------------------------------------------------------------+
#ifndef XAU_NEWS_GATE_MQH
#define XAU_NEWS_GATE_MQH

enum NewsGateState
  {
   NEWS_ALLOW = 0,
   NEWS_BLOCK_BLACKOUT,
   // Kept for compatibility / diagnostics; Evaluate no longer returns these
   // as trade blockers (fail-open: treat as no active blackout).
   NEWS_BLOCK_STALE,
   NEWS_BLOCK_UNKNOWN,
   NEWS_BLOCK_MISSING
  };

class NewsGate
  {
private:
   string        m_file;
   int           m_before_min;
   int           m_after_min;
   int           m_stale_min;
   datetime      m_cache_gmt;
   NewsGateState m_cache_state;
   bool          m_cache_valid;
   datetime      m_last_diag_log;

   bool ReadFileText(string &out_text)
     {
      out_text = "";
      // Wine Mac MT5: FILE_SHARE_READ has been observed to make FileOpen fail.
      int h = FileOpen(m_file, FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
      if(h == INVALID_HANDLE)
        {
         // Fallback without FILE_COMMON (terminal MQL5/Files) for portable Wine quirks.
         h = FileOpen(m_file, FILE_READ|FILE_TXT|FILE_ANSI);
         if(h == INVALID_HANDLE)
            return false;
        }
      while(!FileIsEnding(h))
         out_text += FileReadString(h);
      FileClose(h);
      return (StringLen(out_text) > 0);
     }

   void DiagThrottle(const string msg)
     {
      // Avoid Experts spam when file is missing/stale every bar.
      if(m_last_diag_log != 0 && (TimeCurrent() - m_last_diag_log) < 60)
         return;
      m_last_diag_log = TimeCurrent();
      Print(msg);
     }

   // Extract string value for key, searching only within [from, to).
   bool ExtractJsonStringRange(const string text, const string key, const int from, const int to, string &value)
     {
      string pattern = "\"" + key + "\"";
      int pos = StringFind(text, pattern, from);
      if(pos < 0 || (to >= 0 && pos >= to))
         return false;
      int colon = StringFind(text, ":", pos);
      if(colon < 0 || (to >= 0 && colon >= to))
         return false;
      int q1 = StringFind(text, "\"", colon + 1);
      if(q1 < 0 || (to >= 0 && q1 >= to))
         return false;
      int q2 = StringFind(text, "\"", q1 + 1);
      if(q2 < 0 || (to >= 0 && q2 > to && to >= 0))
         return false;
      // Allow q2 == to boundary edge cases by soft check
      if(to >= 0 && q2 > to)
         return false;
      value = StringSubstr(text, q1 + 1, q2 - q1 - 1);
      return true;
     }

   bool ExtractJsonString(const string text, const string key, string &value)
     {
      // Prefer root fields before the events array.
      int events_pos = StringFind(text, "\"events\"");
      int limit = (events_pos > 0 ? events_pos : -1);
      if(ExtractJsonStringRange(text, key, 0, limit, value))
         return true;
      return ExtractJsonStringRange(text, key, 0, -1, value);
     }

   datetime ParseUtcIso(const string iso)
     {
      if(StringLen(iso) < 19)
         return 0;
      MqlDateTime dt;
      ZeroMemory(dt);
      dt.year = (int)StringToInteger(StringSubstr(iso, 0, 4));
      dt.mon  = (int)StringToInteger(StringSubstr(iso, 5, 2));
      dt.day  = (int)StringToInteger(StringSubstr(iso, 8, 2));
      dt.hour = (int)StringToInteger(StringSubstr(iso, 11, 2));
      dt.min  = (int)StringToInteger(StringSubstr(iso, 14, 2));
      dt.sec  = (int)StringToInteger(StringSubstr(iso, 17, 2));
      // StructToTime uses local/server interpretation; TimeGMT offset handled by caller using TimeGMT().
      return StructToTime(dt);
     }

   bool ExtractEventsArray(const string text, int &arr_start, int &arr_end)
     {
      int key = StringFind(text, "\"events\"");
      if(key < 0)
         return false;
      int bracket = StringFind(text, "[", key);
      if(bracket < 0)
         return false;
      int depth = 0;
      for(int i = bracket; i < StringLen(text); i++)
        {
         ushort ch = StringGetCharacter(text, i);
         if(ch == '[')
            depth++;
         else if(ch == ']')
           {
            depth--;
            if(depth == 0)
              {
               arr_start = bracket + 1;
               arr_end = i;
               return true;
              }
           }
        }
      return false;
     }

   bool NextObject(const string text, const int from, const int limit, int &obj_start, int &obj_end)
     {
      int brace = StringFind(text, "{", from);
      if(brace < 0 || brace >= limit)
         return false;
      int depth = 0;
      for(int i = brace; i < limit; i++)
        {
         ushort ch = StringGetCharacter(text, i);
         if(ch == '{')
            depth++;
         else if(ch == '}')
           {
            depth--;
            if(depth == 0)
              {
               obj_start = brace;
               obj_end = i + 1;
               return true;
              }
           }
        }
      return false;
     }

   // Only confirmed timed high-impact events can blackout.
   // Missing/bad time → not confirmed → do not block.
   bool EventInBlackout(const string obj, const datetime now_gmt)
     {
      string impact;
      if(!ExtractJsonStringRange(obj, "impact", 0, -1, impact))
         return false;
      StringToLower(impact);
      if(impact != "high")
         return false;

      string currency;
      if(ExtractJsonStringRange(obj, "currency", 0, -1, currency))
        {
         StringToUpper(currency);
         // Prefer USD/XAU; still honor high-impact gold titles if currency odd.
         if(currency != "USD" && currency != "XAU")
           {
            string title;
            if(ExtractJsonStringRange(obj, "title", 0, -1, title))
              {
               StringToLower(title);
               if(StringFind(title, "gold") < 0)
                  return false;
              }
            else
               return false;
           }
        }

      string time_utc;
      if(!ExtractJsonStringRange(obj, "time_utc", 0, -1, time_utc))
         return false; // unconfirmed schedule → no blackout

      datetime evt = ParseUtcIso(time_utc);
      if(evt == 0)
         return false; // unparseable time → no blackout

      int before_sec = m_before_min * 60;
      int after_sec  = m_after_min * 60;
      return (now_gmt >= evt - before_sec && now_gmt <= evt + after_sec);
     }

   bool AnyHighImpactBlackout(const string text, const datetime now_gmt)
     {
      int arr_start, arr_end;
      if(!ExtractEventsArray(text, arr_start, arr_end))
         return false;

      int cursor = arr_start;
      int obj_start, obj_end;
      while(NextObject(text, cursor, arr_end, obj_start, obj_end))
        {
         string obj = StringSubstr(text, obj_start, obj_end - obj_start);
         if(EventInBlackout(obj, now_gmt))
            return true;
         cursor = obj_end;
        }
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
      m_cache_gmt = 0;
      m_cache_state = NEWS_ALLOW;
      m_cache_valid = false;
      m_last_diag_log = 0;
     }

   // Fail-open: missing / bad status / stale heartbeat → ALLOW (candle trading continues).
   // Only a confirmed timed high-impact event in the blackout window blocks new entries.
   NewsGateState Evaluate(const datetime now_gmt)
     {
      // One read/decision per GMT second — avoids multi-chart FileOpen races.
      if(m_cache_valid && m_cache_gmt == now_gmt)
         return m_cache_state;

      string text;
      if(!ReadFileText(text))
        {
         DiagThrottle("NewsGate: missing news file — FAIL OPEN (no blackout; trade on candles)");
         m_cache_gmt = now_gmt;
         m_cache_state = NEWS_ALLOW;
         m_cache_valid = true;
         return m_cache_state;
        }

      NewsGateState state = NEWS_ALLOW;

      // Best-effort blackout scan regardless of status/heartbeat quality.
      // Stale/unknown calendars still honor confirmed timed high-impact events if present.
      if(AnyHighImpactBlackout(text, now_gmt))
        {
         Print("NewsGate: blackout active — no new trades (hold open)");
         state = NEWS_BLOCK_BLACKOUT;
        }
      else
        {
         string status;
         if(!ExtractJsonString(text, "status", status))
           {
            DiagThrottle("NewsGate: no status field — FAIL OPEN (no blackout)");
           }
         else
           {
            StringToLower(status);
            if(status == "unknown" || status == "stale" || status == "error" || status != "ok")
              {
               DiagThrottle(StringFormat("NewsGate: status=%s — FAIL OPEN (no blackout)", status));
              }
            else
              {
               string heartbeat;
               if(!ExtractJsonString(text, "heartbeat_utc", heartbeat))
                 {
                  DiagThrottle("NewsGate: no heartbeat — FAIL OPEN (no blackout)");
                 }
               else
                 {
                  datetime hb = ParseUtcIso(heartbeat);
                  if(hb == 0)
                    {
                     DiagThrottle("NewsGate: bad heartbeat — FAIL OPEN (no blackout)");
                    }
                  else
                    {
                     int age_sec = (int)(now_gmt - hb);
                     if(age_sec > m_stale_min * 60 || age_sec < -120)
                        DiagThrottle(StringFormat("NewsGate: stale heartbeat age=%ds — FAIL OPEN (no blackout)", age_sec));
                    }
                 }
              }
           }
        }

      m_cache_gmt = now_gmt;
      m_cache_state = state;
      m_cache_valid = true;
      return state;
     }
  };

#endif // XAU_NEWS_GATE_MQH
