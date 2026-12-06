#ifndef WAVEBOT_WB5_VISUAL_MQH
#define WAVEBOT_WB5_VISUAL_MQH

// 5-second visual transport. The price series is REAL tick-derived S5 OHLC.
// MT5 has no native S5 period: the custom-symbol M1 chart uses one synthetic
// M1 bar per real S5 bar. The chart clock is therefore a VIRTUAL index clock;
// the accurate market time is preserved in real_volume and event tooltips.
// No orders, indicator callbacks, or signal-rule changes originate here.

#define WB5V_BASE_CLOCK D'1970.01.02 00:00:00'
#define WB5V_BUFFER_SIZE 128

static bool g_wb5v_enabled=false;
static string g_wb5v_source="";
static string g_wb5v_custom="";
static string g_wb5v_file="";
static datetime g_wb5v_from=0;
static long g_wb5v_chart=0;
static MqlRates g_wb5v_pending[];
static int g_wb5v_used=0;
static int g_wb5v_file_handle=INVALID_HANDLE;
static long g_wb5v_last_bar_time=-1;
static int g_wb5v_dropped_events=0;
static int g_wb5v_dropped_bars=0;
static ulong g_wb5v_last_live_update=0;
static datetime g_wb5v_last_partial_bucket=0;

inline string WB5V_Sanitize(string value)
{
   StringReplace(value,".","_");
   StringReplace(value,"/","_");
   StringReplace(value,"\\","_");
   StringReplace(value,":","_");
   return value;
}

inline string WB5V_SymbolName(const string source)
{
   return "WB5_"+WB5V_Sanitize(source);
}

inline string WB5V_EventFile(const string source)
{
   return "WB5_"+WB5V_Sanitize(source)+"_events.wb5";
}

inline datetime WB5V_MapTime(const datetime real_time)
{
   if(g_wb5v_from==0 || real_time<g_wb5v_from) return 0;
   return (datetime)((long)WB5V_BASE_CLOCK+((long)(real_time-g_wb5v_from)/5)*60);
}

inline void WB5V_Flush()
{
   if(!g_wb5v_enabled) return;
   if(g_wb5v_used>0)
   {
      ResetLastError();
      const int written=CustomRatesUpdate(g_wb5v_custom,g_wb5v_pending,(uint)g_wb5v_used);
      if(written!=g_wb5v_used)
      {
         g_wb5v_dropped_bars+=g_wb5v_used;
         Print("[WB5-VIS] ERROR CustomRatesUpdate written=",written,
               " wanted=",g_wb5v_used," err=",GetLastError());
      }
      g_wb5v_used=0;
   }
   if(g_wb5v_file_handle!=INVALID_HANDLE) FileFlush(g_wb5v_file_handle);
}

inline void WB5V_Close()
{
   WB5V_Flush();
   if(g_wb5v_file_handle!=INVALID_HANDLE)
   {
      FileClose(g_wb5v_file_handle);
      g_wb5v_file_handle=INVALID_HANDLE;
   }
   if(g_wb5v_enabled)
      Print("[WB5-VIS] Stop ",g_wb5v_custom,
            " lost-batch-bars=",g_wb5v_dropped_bars,
            " lost-event-writes=",g_wb5v_dropped_events);
   g_wb5v_enabled=false;
}

inline bool WB5V_Begin(const string source,const datetime start,const bool enabled)
{
   WB5V_Close();
   if(!enabled) return true;
   if(source=="" || start<=0) return false;
   g_wb5v_source=source;
   g_wb5v_from=(datetime)((long)start/5*5);
   g_wb5v_custom=WB5V_SymbolName(source);
   g_wb5v_file=WB5V_EventFile(source);
   g_wb5v_used=0;
   g_wb5v_dropped_events=0;
   g_wb5v_dropped_bars=0;
   g_wb5v_last_bar_time=-1;
   g_wb5v_last_live_update=0;
   g_wb5v_last_partial_bucket=0;
   ArrayResize(g_wb5v_pending,WB5V_BUFFER_SIZE);

   bool custom=false;
   const bool exists=SymbolExist(g_wb5v_custom,custom);
   if(exists && !custom)
   {
      Print("[WB5-VIS] Refusing non-custom symbol collision: ",g_wb5v_custom);
      return false;
   }
   if(!exists && !CustomSymbolCreate(g_wb5v_custom,"WaveBot\\FiveSecond",source))
   {
      Print("[WB5-VIS] CustomSymbolCreate FAILED err=",GetLastError());
      return false;
   }
   if(!SymbolSelect(g_wb5v_custom,true))
   {
      Print("[WB5-VIS] SymbolSelect FAILED err=",GetLastError());
      return false;
   }
   // Invalidate an older native-signal archive BEFORE rebuilding the chart.
   // Otherwise an EA restarted with the same start date could mistakenly
   // consume SRs from a different tick-data generation. Refuse to generate
   // a new chart if Windows cannot safely invalidate the old archive.
   const string native_file="WB5_"+WB5V_Sanitize(source)+"_native_sr.wb5";
   if(FileIsExist(native_file,FILE_COMMON))
   {
      ResetLastError();
      if(!FileDelete(native_file,FILE_COMMON))
      {
         Print("[WB5-VIS] REFUSED rebuild: cannot invalidate stale native SR archive ",
               native_file," err=",GetLastError());
         return false;
      }
   }
   // The custom symbol belongs exclusively to this view. Rebuild its entire
   // data range only when the independently reconstructed real tick world resets.
   ResetLastError();
   CustomRatesDelete(g_wb5v_custom,WB5V_BASE_CLOCK,D'3000.01.01 00:00:00');

   ResetLastError();
   g_wb5v_file_handle=FileOpen(g_wb5v_file,
      FILE_COMMON|FILE_BIN|FILE_WRITE|FILE_SHARE_READ);
   if(g_wb5v_file_handle==INVALID_HANDLE)
   {
      Print("[WB5-VIS] Cannot open event archive ",g_wb5v_file,
            " err=",GetLastError());
      return false;
   }
   g_wb5v_enabled=true;
   // Four fixed-size header fields: magic(4), version(4), start(8), clock(8).
   FileWriteInteger(g_wb5v_file_handle,0x57423556,INT_VALUE);
   FileWriteInteger(g_wb5v_file_handle,2,INT_VALUE);
   FileWriteLong(g_wb5v_file_handle,(long)g_wb5v_from);
   FileWriteLong(g_wb5v_file_handle,(long)WB5V_BASE_CLOCK);
   FileFlush(g_wb5v_file_handle);
   g_wb5v_chart=ChartOpen(g_wb5v_custom,PERIOD_M1);
   if(g_wb5v_chart==0)
      Print("[WB5-VIS] ChartOpen failed. Open this custom M1 symbol manually: ",
            g_wb5v_custom," err=",GetLastError());
   if(g_wb5v_chart>0)
   {
      ChartSetInteger(g_wb5v_chart,CHART_SHOW_GRID,false);
      ChartSetInteger(g_wb5v_chart,CHART_AUTOSCROLL,true);
   }
   Print("[WB5-VIS] Custom M1 proxy=",g_wb5v_custom,
         " | each displayed candle represents REAL 5 seconds | accurate time in tooltip");
   return true;
}

inline void WB5V_AddBar(const MqlRates &real_bar)
{
   if(!g_wb5v_enabled) return;
   const datetime synthetic=WB5V_MapTime(real_bar.time);
   if(synthetic<=0) return;
   if(g_wb5v_last_bar_time>=0 && (long)synthetic<=g_wb5v_last_bar_time)
   {
      Print("[WB5-VIS] Out-of-order closed 5s candle: ",
            TimeToString(real_bar.time,TIME_DATE|TIME_SECONDS));
      g_wb5v_dropped_bars++;
      return;
   }
   MqlRates r=real_bar;
   r.time=synthetic;
   // The original UNIX timestamp is preserved for a viewer/diagnostic EA.
   r.real_volume=(long)real_bar.time;
   g_wb5v_last_bar_time=(long)synthetic;
   g_wb5v_pending[g_wb5v_used]=r;
   g_wb5v_used++;
   if(g_wb5v_used>=WB5V_BUFFER_SIZE) WB5V_Flush();
}

inline void WB5V_ShowBuilding(const MqlRates &real_bar,const ulong tick_msc)
{
   if(!g_wb5v_enabled) return;
   if(real_bar.time==g_wb5v_last_partial_bucket &&
      tick_msc>=g_wb5v_last_live_update &&
      tick_msc-g_wb5v_last_live_update<500) return;
   g_wb5v_last_live_update=tick_msc;
   g_wb5v_last_partial_bucket=real_bar.time;
   WB5V_Flush();
   const datetime synthetic=WB5V_MapTime(real_bar.time);
   if(synthetic<=0) return;
   MqlRates current[];
   ArrayResize(current,1);
   current[0]=real_bar;
   current[0].time=synthetic;
   current[0].real_volume=(long)real_bar.time;
   if(CustomRatesUpdate(g_wb5v_custom,current,1)!=1)
      Print("[WB5-VIS] Building bar update failed err=",GetLastError());
}

inline int WB5V_EventCode(const string name)
{
   if(name=="C1") return 1;
   if(name=="W2") return 2;
   if(name=="W3") return 3;
   if(name=="HW") return 4;
   if(name=="SR") return 5;
   if(name=="MTC") return 6;
   if(name=="T") return 7;
   if(name=="W2S1") return 8;
   if(name=="W2S2") return 9;
   if(name=="W2S3") return 10;
   if(name=="W3S1") return 11;
   if(name=="W3S2") return 12;
   if(name=="W3S3") return 13;
   if(name=="W3C1") return 14;
   if(name=="NSR") return 15; // original engine StrongRange, verified tick
   return 0;
}

inline void WB5V_Event(const string event_code,const Direction dir,
                       const int wave_id,const datetime real_time,
                       const double price,const ulong tick_msc,
                       const datetime zone_start=0,
                       const double zone_other_price=0.0)
{
   if(!g_wb5v_enabled || g_wb5v_file_handle==INVALID_HANDLE ||
      real_time<g_wb5v_from) return;
   const int code=WB5V_EventCode(event_code);
   if(code==0) return;
   // Fixed 52-byte v2 record. The extra real start/price supports SR zones.
   // Binary chart transport is NOT a statement/CSV/trading log.
   uint written=0;
   written+=FileWriteInteger(g_wb5v_file_handle,code,INT_VALUE);
   written+=FileWriteInteger(g_wb5v_file_handle,(int)dir,INT_VALUE);
   written+=FileWriteInteger(g_wb5v_file_handle,wave_id,INT_VALUE);
   written+=FileWriteLong(g_wb5v_file_handle,(long)real_time);
   written+=FileWriteDouble(g_wb5v_file_handle,price);
   written+=FileWriteLong(g_wb5v_file_handle,(long)tick_msc);
   written+=FileWriteLong(g_wb5v_file_handle,(long)zone_start);
   written+=FileWriteDouble(g_wb5v_file_handle,zone_other_price);
   if(written!=52) g_wb5v_dropped_events++;
}

#endif // WAVEBOT_WB5_VISUAL_MQH
