#ifndef WAVEBOT_TRIGGER_TYPE1_MQH
#define WAVEBOT_TRIGGER_TYPE1_MQH

#include <WaveBot/Types.mqh>
#include <WaveBot/Markers.mqh>
#include <WaveBot/WB5Visual.mqh>

// Five-second virtual market world. No non-standard MT5 timeframe is used.
// Every candle is formed ONLY from actual COPY_TICKS_ALL price updates, and
// empty five-second windows are not converted into fictitious candles.
// All structural breaks use WICKS / the tick price (strictly beyond level).
// The directional candle counts of the major Wave2/Wave3 algorithms remain:
// UP W2: red lower-low steps (2 if C1 red, otherwise 3);
// UP W3: green higher-high steps (2 if C1 green, otherwise 3).
// DOWN is the exact mirror. Inside candles do not count as steps.
// W2/W3 are confirmed on CLOSED five-second candles. HW and SW can complete
// on the exact tick after their prerequisites have become causally available.
// The independent five-second MTC state uses ordered opposite W2/W3 pairs;
// the first opposing pair is a pullback, the second switches candle trend.
// A reference break after an armed HW is the special opposite MTC path.
// No five-second IMB detection, drawing, trading, or ordinary invalidator
// module is installed. The minimal wave-anchor guards prevent false pairs.

#define WB5_MAX_ACTIVE_WAVES 4096
#define WB5_RECENT_BAR_CAPACITY 2048
#define WB5_TICK_BLOCK_SECONDS 1800

enum WB5_WAVE_STAGE
{
   WB5_W2=0,
   WB5_W3=1,
   WB5_HW=2,
   WB5_SW=3,
   WB5_DONE=4,
   WB5_BAD=5
};

struct WB5Wave
{
   int id;
   Direction dir;
   WB5_WAVE_STAGE stage;
   long first_index;
   datetime c1_time;
   double c1_high;
   double c1_low;
   double c1_eff_low;
   double c1_eff_high;
   int w2_need;
   int w2_count;
   double w2_barrier;
   double w2_extreme;
   datetime w2_end_time;
   double w3_c1_high;
   double w3_c1_low;
   double w3_eff_low;
   double w3_eff_high;
   datetime w3_c1_time;
   int w3_need;
   int w3_count;
   double w3_barrier;
   bool w3_broken;
   datetime w3_time;
   double original_reference;
   datetime original_reference_time;
   double c1_hw_level;
   datetime c1_hw_time;
   datetime hw_time;
   ulong hw_msc;
   double sw_c1_level;
   datetime sw_c1_time;
};

struct WB5StrongRange
{
   int wave_id;
   Direction dir;
   datetime candle_time;       // actual virtual 5s candle containing SW
   ulong tick_msc;            // EXACT SW crossing timestamp
   double hw_c1_level;
   double sw_c1_level;
   int mtc_epoch;
   bool emitted;              // one visual event, even after historical replays
};

struct WB5MTC
{
   Direction dir;
   ulong tick_msc;
   datetime candle_time;
   string reason;
   int epoch;
};

struct WB5Trend
{
   bool active;
   Direction dir;
   double reference;
   datetime reference_time;
   bool special_armed;
   int opposite_pair_count;
   datetime last_pair_up;
   datetime last_pair_down;
   int epoch;
};

static WB5Wave g_wb5_waves[];
static int g_wb5_wave_count=0;
static int g_wb5_wave_capacity=0;
static int g_wb5_next_id=1;
static long g_wb5_candle_index=0;
static WB5StrongRange g_wb5_sr[];
static int g_wb5_sr_count=0;
static WB5MTC g_wb5_mtc[];
static int g_wb5_mtc_count=0;
static WB5Trend g_wb5_trend;
// The most recent genuine OHLC five-second candles are queryable for
// diagnostics. The complete historical sequence is STREAMED (not duplicated
// in millions of RAM-resident bars) and all SR/MTC events remain archived.
static MqlRates g_wb5_recent_bars[WB5_RECENT_BAR_CAPACITY];
static int g_wb5_recent_count=0;
static int g_wb5_recent_next=0;
static MqlRates g_wb5_bar;
static bool g_wb5_has_bar=false;
static ulong g_wb5_bar_last_msc=0;
static ulong g_wb5_last_tick_msc=0;
static ulong g_wb5_first_tick_msc=0;
static int g_wb5_last_equal_ticks=0;
static bool g_wb5_have_tick=false;
static double g_wb5_previous_high=0.0;
static double g_wb5_previous_low=0.0;
static bool g_wb5_cluster_on=false;
static double g_wb5_cluster_high=0.0;
static double g_wb5_cluster_low=0.0;
static int g_wb5_expired_count=0;
static bool g_wb5_history_complete=false;
static bool g_wb5_data_error=false;
static string g_wb5_symbol="";
static datetime g_wb5_history_from=0;
static datetime g_wb5_history_to=0;
static int g_wb5_w2_total=0;
static int g_wb5_w3_total=0;
static int g_wb5_hw_total=0;
static int g_wb5_sw_total=0;
static int g_wb5_ignored_ticks=0;

// Coordinator permission is independent of the continuously reconstructed
// five-second wave world. A reset disarms only permission; it does not rewind
// five-second market history or remove earlier completed trigger events.
static bool g_t1_ready=false;
static Direction g_t1_direction=DIR_UP;
static string g_t1_generation="";
static datetime g_t1_ready_time=0;
static ulong g_t1_ready_msc=0;
static datetime g_t1_last_bar_time=0;
static int g_t1_event_count=0;
static T1TriggerEvent g_t1_events[];

void T1_FlushAllowedRanges(const ulong exclusive_end_msc);

inline Direction WB5_Opposite(const Direction dir)
{
   return (dir==DIR_UP ? DIR_DOWN : DIR_UP);
}

inline string WB5_DirectionName(const Direction dir)
{
   return (dir==DIR_UP ? "UP" : "DOWN");
}

inline double WB5_TickPrice(const MqlTick &t)
{
   if(t.bid>0.0) return t.bid;
   if(t.last>0.0) return t.last;
   return t.ask;
}

inline bool WB5_ForwardBreak(const Direction dir,const double p,const double level)
{
   return (dir==DIR_UP ? p>level : p<level);
}

inline bool WB5_BackwardBreak(const Direction dir,const double p,const double level)
{
   return (dir==DIR_UP ? p<level : p>level);
}

inline bool WB5_IsOppositeStep(const Direction dir,const MqlRates &bar)
{
   return (dir==DIR_UP ? bar.close<bar.open : bar.close>bar.open);
}

inline bool WB5_IsDirectionalStep(const Direction dir,const MqlRates &bar)
{
   return (dir==DIR_UP ? bar.close>bar.open : bar.close<bar.open);
}

inline double WB5_ForwardExtreme(const Direction dir,const MqlRates &bar)
{
   return (dir==DIR_UP ? bar.high : bar.low);
}

inline double WB5_BackwardExtreme(const Direction dir,const MqlRates &bar)
{
   return (dir==DIR_UP ? bar.low : bar.high);
}

inline int WB5_W2Required(const Direction dir,const MqlRates &c1)
{
   if(dir==DIR_UP) return (c1.close<c1.open ? 2 : 3);
   return (c1.close>c1.open ? 2 : 3);
}

inline int WB5_W3Required(const Direction dir,const MqlRates &c1)
{
   if(dir==DIR_UP) return (c1.close>c1.open ? 2 : 3);
   return (c1.close<c1.open ? 2 : 3);
}

// Full original-logic WaveBot S5 StrongRange transport, reconstructed from
// the custom-chart EA. No fabricated tick/time is accepted as a T event.
static WB5StrongRange g_wb5_native_sr[];
static int g_wb5_native_count=0;
static bool g_wb5_native_ready=false;
static int g_wb5_native_seen_count=-1;
static int g_wb5_native_seen_hash=0;
static bool g_wb5_native_first_ready=false;

inline int WB5_RangeCount()
{
   return (InpFiveSecondSignalSource==WB5_SIGNAL_NATIVE ?
           g_wb5_native_count : g_wb5_sr_count);
}

inline bool WB5_IsNativeReady()
{
   return g_wb5_native_ready;
}

inline bool WB5_FindFirstTickCross(const string sym,const ulong bucket_msc,
                                  const Direction dir,const double level,
                                  ulong &crossing_msc)
{
   crossing_msc=0;
   if(level<=0.0) return false;
   MqlTick quotes[];
   ResetLastError();
   const int n=CopyTicksRange(sym,quotes,COPY_TICKS_ALL,
                              bucket_msc,bucket_msc+4999);
   if(n<=0) return false;
   for(int i=0;i<n;i++)
   {
      const double px=WB5_TickPrice(quotes[i]);
      if(px>0.0 && WB5_ForwardBreak(dir,px,level))
      {
         crossing_msc=quotes[i].time_msc;
         return true;
      }
   }
   return false;
}

inline void WB5_SortNativeRanges()
{
   // Insertion order from native nested scans is not guaranteed. A normal
   // O(n log n) heapsort is needed before T1_ProcessBar binary seeks.
   const int n=g_wb5_native_count;
   for(int start=n/2-1;start>=0;start--)
   {
      int root=start;
      while(root*2+1<n)
      {
         int child=root*2+1;
         if(child+1<n &&
            g_wb5_native_sr[child+1].tick_msc>
            g_wb5_native_sr[child].tick_msc) child++;
         if(g_wb5_native_sr[root].tick_msc>=
            g_wb5_native_sr[child].tick_msc) break;
         WB5StrongRange tmp=g_wb5_native_sr[root];
         g_wb5_native_sr[root]=g_wb5_native_sr[child];
         g_wb5_native_sr[child]=tmp;
         root=child;
      }
   }
   for(int end=n-1;end>0;end--)
   {
      WB5StrongRange tmp=g_wb5_native_sr[end];
      g_wb5_native_sr[end]=g_wb5_native_sr[0];
      g_wb5_native_sr[0]=tmp;
      int root=0;
      while(root*2+1<end)
      {
         int child=root*2+1;
         if(child+1<end &&
            g_wb5_native_sr[child+1].tick_msc>
            g_wb5_native_sr[child].tick_msc) child++;
         if(g_wb5_native_sr[root].tick_msc>=
            g_wb5_native_sr[child].tick_msc) break;
         WB5StrongRange t=g_wb5_native_sr[root];
         g_wb5_native_sr[root]=g_wb5_native_sr[child];
         g_wb5_native_sr[child]=t;
         root=child;
      }
   }
}

// Returns true only on a newly committed native snapshot. Source changes
// update a second independent list, leaving tick-derived graphical events
// and their archived market state untouched.
inline bool T1_RefreshNativeArchive()
{
   if(InpFiveSecondSignalSource!=WB5_SIGNAL_NATIVE ||
      WB_RuntimeTF()!=PERIOD_M1 || InpS5ChartAnalysisMode ||
      g_wb5_symbol=="" || !g_wb5_history_complete || g_wb5_data_error)
      return false;
   const string file=WB5N_SignalFile(g_wb5_symbol);
   const int h=FileOpen(file,FILE_COMMON|FILE_BIN|FILE_READ|
                       FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h==INVALID_HANDLE) return false; // fail closed before native EA attaches
   const long bytes=(long)FileSize(h);
   if(bytes<36)
   {
      FileClose(h);
      return false;
   }
   const int magic=FileReadInteger(h,INT_VALUE);
   const int ver=FileReadInteger(h,INT_VALUE);
   const datetime real_from=(datetime)FileReadLong(h);
   const datetime virtual_from=(datetime)FileReadLong(h);
   const int committed=FileReadInteger(h,INT_VALUE);
   const int count=FileReadInteger(h,INT_VALUE);
   const int fingerprint=FileReadInteger(h,INT_VALUE);
   if(magic!=WB5N_MAGIC || ver!=WB5N_VERSION || committed!=1 ||
      count<0 || count>2000000 ||
      bytes!=36+(long)count*WB5N_EVENT_BYTES ||
      real_from!=(datetime)((long)g_wb5_history_from/5*5) ||
      virtual_from!=D'1970.01.02 00:00:00')
   {
      FileClose(h);
      return false;
   }
   if(g_wb5_native_ready &&
      count==g_wb5_native_seen_count &&
      fingerprint==g_wb5_native_seen_hash)
   {
      FileClose(h);
      return false;
   }
   WB5StrongRange fresh[];
   bool fresh_new[];
   int n=0;
   bool valid=true;
   uint computed_fingerprint=216613626;
   for(int i=0;i<count;i++)
   {
      const int d=FileReadInteger(h,INT_VALUE);
      const datetime synthetic=(datetime)FileReadLong(h);
      const double reference=FileReadDouble(h);
      const int native_id=FileReadInteger(h,INT_VALUE);
      const uint item_hash=(uint)((long)synthetic ^
                         (long)MathRound(reference*100000.0) ^
                         d ^ native_id);
      computed_fingerprint=(computed_fingerprint*33)^item_hash;
      if((d!=0 && d!=1) || reference<=0.0 ||
         synthetic<virtual_from ||
         (long)(synthetic-virtual_from)%60!=0)
      {
         valid=false;
         break;
      }
      const datetime real=(datetime)((long)real_from+
                            ((long)(synthetic-virtual_from)/60)*5);
      if(real<g_wb5_history_from) continue;
      const ulong start_msc=(ulong)((long)real)*1000;
      const Direction dir=(Direction)d;
      ulong crossing=0;
      if(!WB5_FindFirstTickCross(g_wb5_symbol,start_msc,dir,
                                 reference,crossing))
      {
         // A native OHLC breakout without supporting real ticks must never
         // become a trigger. It remains visible on the native chart for audit.
         continue;
      }
      if(ArrayResize(fresh,n+1,256)!=n+1 ||
         ArrayResize(fresh_new,n+1,256)!=n+1)
      {
         valid=false;
         break;
      }
      WB5StrongRange sr;
      bool was_known=false;
      sr.wave_id=native_id;
      sr.dir=dir;
      sr.candle_time=real;
      sr.tick_msc=crossing;
      sr.hw_c1_level=reference;
      sr.sw_c1_level=0.0;
      sr.mtc_epoch=0;
      sr.emitted=false;
      // Preserve emitted signals through a fresh native snapshot while the
      // real M1 Coordinator generation is unchanged (no duplicate T).
      int lo=0,hi=g_wb5_native_count;
      while(lo<hi)
      {
         const int mid=(lo+hi)/2;
         if(g_wb5_native_sr[mid].tick_msc<crossing) lo=mid+1;
         else hi=mid;
      }
      while(lo<g_wb5_native_count &&
            g_wb5_native_sr[lo].tick_msc==crossing)
      {
         if(g_wb5_native_sr[lo].dir==dir &&
            g_wb5_native_sr[lo].hw_c1_level==reference &&
            g_wb5_native_sr[lo].wave_id==native_id)
         {
            was_known=true;
            sr.emitted=g_wb5_native_sr[lo].emitted;
            break;
         }
         lo++;
      }
      fresh[n]=sr;
      fresh_new[n]=!was_known;
      n++;
   }
   FileSeek(h,24,SEEK_SET);
   const int committed_again=FileReadInteger(h,INT_VALUE);
   const int count_again=FileReadInteger(h,INT_VALUE);
   const int fingerprint_again=FileReadInteger(h,INT_VALUE);
   FileClose(h);
   if(!valid || committed_again!=committed || count_again!=count ||
      fingerprint_again!=fingerprint ||
      (int)computed_fingerprint!=fingerprint)
   {
      Print("[WB5-NATIVE] Rejected damaged/inconsistent SR snapshot.");
      return false;
   }
   // Publish visual events ONLY after verifying a fully committed,
   // consistent native snapshot; never display in-flight/partial reads.
   for(int k=0;k<n;k++)
      if(fresh_new[k])
         WB5V_Event("NSR",fresh[k].dir,fresh[k].wave_id,
                    fresh[k].candle_time,fresh[k].hw_c1_level,
                    fresh[k].tick_msc);
   const bool before=g_wb5_native_ready;
   ArrayFree(g_wb5_native_sr);
   g_wb5_native_count=n;
   if(ArrayResize(g_wb5_native_sr,n)!=n) return false;
   for(int k=0;k<n;k++) g_wb5_native_sr[k]=fresh[k];
   WB5_SortNativeRanges();
   g_wb5_native_seen_count=count;
   g_wb5_native_seen_hash=fingerprint;
   g_wb5_native_ready=true;
   WB5V_Flush();
   if(!before) g_wb5_native_first_ready=true;
   Print("[WB5-NATIVE] Verified original-logic SR snapshot: ",
         count," native events; ",n," with exact confirming real ticks.");
   return true;
}

inline bool T1_NativeFirstReady()
{
   if(!g_wb5_native_first_ready) return false;
   g_wb5_native_first_ready=false;
   return true;
}

inline void WB5_ResetWorld()
{
   ArrayFree(g_wb5_waves);
   ArrayFree(g_wb5_sr);
   ArrayFree(g_wb5_mtc);
   ArrayFree(g_wb5_native_sr);
   g_wb5_native_count=0;
   g_wb5_native_ready=false;
   g_wb5_native_seen_count=-1;
   g_wb5_native_seen_hash=0;
   g_wb5_native_first_ready=false;
   g_wb5_wave_count=0;
   g_wb5_wave_capacity=0;
   g_wb5_next_id=1;
   g_wb5_candle_index=0;
   g_wb5_recent_count=0;
   g_wb5_recent_next=0;
   g_wb5_sr_count=0;
   g_wb5_mtc_count=0;
   g_wb5_trend.active=false;
   g_wb5_trend.dir=DIR_UP;
   g_wb5_trend.reference=0.0;
   g_wb5_trend.reference_time=0;
   g_wb5_trend.special_armed=false;
   g_wb5_trend.opposite_pair_count=0;
   g_wb5_trend.last_pair_up=0;
   g_wb5_trend.last_pair_down=0;
   g_wb5_trend.epoch=0;
   g_wb5_has_bar=false;
   g_wb5_bar_last_msc=0;
   g_wb5_last_tick_msc=0;
   g_wb5_first_tick_msc=0;
   g_wb5_last_equal_ticks=0;
   g_wb5_have_tick=false;
   g_wb5_previous_high=0.0;
   g_wb5_previous_low=0.0;
   g_wb5_cluster_on=false;
   g_wb5_cluster_high=0.0;
   g_wb5_cluster_low=0.0;
   g_wb5_expired_count=0;
   g_wb5_history_complete=false;
   g_wb5_data_error=false;
   g_wb5_symbol="";
   g_wb5_history_from=0;
   g_wb5_history_to=0;
   g_wb5_w2_total=0;
   g_wb5_w3_total=0;
   g_wb5_hw_total=0;
   g_wb5_sw_total=0;
   g_wb5_ignored_ticks=0;
}

inline void T1_ResetGlobals()
{
   g_t1_ready=false;
   g_t1_direction=DIR_UP;
   g_t1_generation="";
   g_t1_ready_time=0;
   g_t1_ready_msc=0;
   g_t1_last_bar_time=0;
   ArrayFree(g_t1_events);
   g_t1_event_count=0;
   // Do not throw away months of reconstructed ticks on a parent refresh.
   // The next T1_BuildFiveSecondHistory call checks symbol/window identity.
   for(int i=0;i<g_wb5_sr_count;i++)
      g_wb5_sr[i].emitted=false;
   for(int j=0;j<g_wb5_native_count;j++)
      g_wb5_native_sr[j].emitted=false;
}

inline void T1_OnPipelineReset(const datetime event_time,const string reason)
{
   if(g_t1_ready && event_time>0)
      T1_FlushAllowedRanges((ulong)((long)event_time)*1000);
   if(g_t1_ready && InpDebugPrints)
      Print("[WB5-T1] DISARM ",reason," at ",TimeToString(event_time,TIME_DATE|TIME_SECONDS));
   g_t1_ready=false;
   g_t1_generation="";
   g_t1_ready_time=0;
   g_t1_ready_msc=0;
   g_t1_last_bar_time=0;
}

inline void T1_OnTriggerReady(const Direction dir,const datetime event_time,
                              const string generation,const ulong exact_msc)
{
   g_t1_ready=true;
   g_t1_direction=dir;
   g_t1_generation=generation;
   g_t1_ready_time=event_time;
   // If exact C4 tick data are unavailable, fail closed for same-minute events
   // rather than declaring a Strong Range that occurred before Ready.
   g_t1_ready_msc=(exact_msc>0 ? exact_msc :
                    (ulong)((long)event_time+60)*1000);
   g_t1_last_bar_time=0;
   if(InpDebugPrints)
      Print("[WB5-T1] ARMED ",WB5_DirectionName(dir),
            " generation=",generation," ready_msc=",g_t1_ready_msc,
            (exact_msc==0 ? " (no matching real tick; same minute excluded)" : ""));
}

inline bool T1_IsArmed() { return g_t1_ready; }
inline int T1_TriggerEventCount() { return g_t1_event_count; }
inline bool T1_GetTriggerEvent(const int index,T1TriggerEvent &out)
{
   if(index<0 || index>=g_t1_event_count) return false;
   out=g_t1_events[index];
   return true;
}
inline int T1_PrimaryCandidateID() { return 0; } // old candle candidates retired

inline ulong T1_FirstM1IMBTouchMsc(const string sym,const datetime minute,
                                    const Direction dir,const double edge)
{
   if(minute<=0 || edge<=0.0) return 0;
   MqlTick ticks[];
   const ulong lo=(ulong)((long)minute)*1000;
   const ulong hi=(ulong)((long)minute+60)*1000-1;
   int count=-1;
   for(int attempt=0;attempt<3;attempt++)
   {
      ResetLastError();
      count=CopyTicksRange(sym,ticks,COPY_TICKS_ALL,lo,hi);
      if(count>=0) break;
      Sleep(30);
   }
   if(count<=0) return 0;
   for(int i=0;i<count;i++)
   {
      const double p=WB5_TickPrice(ticks[i]);
      if(p<=0.0) continue;
      if(dir==DIR_UP ? p<=edge : p>=edge)
         return ticks[i].time_msc;
   }
   return 0;
}

inline void WB5_MTCEvent(const Direction new_dir,const ulong tick_msc,
                         const string reason)
{
   if(g_wb5_trend.active && g_wb5_trend.dir==new_dir) return;
   g_wb5_trend.active=true;
   g_wb5_trend.dir=new_dir;
   g_wb5_trend.reference=0.0;
   g_wb5_trend.reference_time=0;
   g_wb5_trend.special_armed=false;
   g_wb5_trend.opposite_pair_count=0;
   g_wb5_trend.epoch++;
   const int n=g_wb5_mtc_count+1;
   if(ArrayResize(g_wb5_mtc,n)!=n)
   {
      g_wb5_data_error=true;
      return;
   }
   g_wb5_mtc_count=n;
   g_wb5_mtc[n-1].dir=new_dir;
   g_wb5_mtc[n-1].tick_msc=tick_msc;
   g_wb5_mtc[n-1].candle_time=(datetime)((long)(tick_msc/5000)*5);
   g_wb5_mtc[n-1].reason=reason;
   g_wb5_mtc[n-1].epoch=g_wb5_trend.epoch;
   const double mtc_price=(g_wb5_has_bar ? g_wb5_bar.close :
                             (g_wb5_recent_count>0 ?
                              g_wb5_recent_bars[(g_wb5_recent_next+WB5_RECENT_BAR_CAPACITY-1)%WB5_RECENT_BAR_CAPACITY].close:0.0));
   if(mtc_price>0.0) WB5V_Event("MTC",new_dir,0,g_wb5_mtc[n-1].candle_time,mtc_price,tick_msc);
   if(InpDebugPrints)
      Print("[WB5] MTC ",WB5_DirectionName(new_dir)," ",reason,
            " time_msc=",tick_msc);
}

inline void WB5_ConfirmPair(WB5Wave &w,const MqlRates &bar,
                            const ulong available_msc)
{
   if(w.stage!=WB5_W3) return;
   w.stage=WB5_HW;
   w.w3_time=bar.time;
   w.original_reference=(w.dir==DIR_UP ? w.w3_c1_low : w.w3_c1_high);
   w.original_reference_time=w.w3_c1_time;
   w.c1_hw_level=WB5_ForwardExtreme(w.dir,bar);
   w.c1_hw_time=bar.time;
   g_wb5_w3_total++;
   WB5V_Event("W3",w.dir,w.id,bar.time,w.c1_hw_level,available_msc);
   if(!g_wb5_trend.active)
   {
      g_wb5_trend.active=true;
      g_wb5_trend.dir=w.dir;
      g_wb5_trend.reference=w.original_reference;
      g_wb5_trend.reference_time=w.original_reference_time;
      g_wb5_trend.special_armed=false;
      g_wb5_trend.epoch++;
   }
   const bool fresh=(w.dir==DIR_UP ?
                     g_wb5_trend.last_pair_up!=bar.time :
                     g_wb5_trend.last_pair_down!=bar.time);
   if(fresh)
   {
      if(w.dir==DIR_UP) g_wb5_trend.last_pair_up=bar.time;
      else g_wb5_trend.last_pair_down=bar.time;
      if(w.dir!=g_wb5_trend.dir)
      {
         g_wb5_trend.opposite_pair_count++;
         if(g_wb5_trend.opposite_pair_count>=2)
         {
            WB5_MTCEvent(w.dir,available_msc,"SECOND_OPPOSITE_W2W3");
            g_wb5_trend.reference=w.original_reference;
            g_wb5_trend.reference_time=w.original_reference_time;
         }
      }
      else
      {
         g_wb5_trend.opposite_pair_count=0;
         if(!g_wb5_trend.special_armed)
         {
            g_wb5_trend.reference=w.original_reference;
            g_wb5_trend.reference_time=w.original_reference_time;
         }
      }
   }
   if(InpDebugPrints && g_wb5_w3_total<=30)
      Print("[WB5] W2/W3 ",WB5_DirectionName(w.dir),
            " C1=",TimeToString(w.c1_time,TIME_DATE|TIME_SECONDS),
            " W3=",TimeToString(bar.time,TIME_DATE|TIME_SECONDS));
}

inline void WB5_NewW2Seed(const Direction dir,const MqlRates &bar,
                              const double next_bar_open)
{
   // A bounded, checked wave pool is preferable to silent eviction of valid
   // candidates. If it overflows, the reconstruction is marked INCOMPLETE.
   if(g_wb5_wave_count>=WB5_MAX_ACTIVE_WAVES)
   {
      g_wb5_data_error=true;
      return;
   }
   const int n=g_wb5_wave_count+1;
   if(n>g_wb5_wave_capacity)
   {
      int desired=(g_wb5_wave_capacity==0 ? 64 :
                   g_wb5_wave_capacity*2);
      if(desired>WB5_MAX_ACTIVE_WAVES) desired=WB5_MAX_ACTIVE_WAVES;
      if(ArrayResize(g_wb5_waves,desired)!=desired)
      {
         g_wb5_data_error=true;
         return;
      }
      g_wb5_wave_capacity=desired;
   }
   WB5Wave w;
   w.id=g_wb5_next_id++;
   w.dir=dir;
   w.stage=WB5_W2;
   w.first_index=g_wb5_candle_index;
   w.c1_time=bar.time;
   w.c1_high=bar.high;
   w.c1_low=bar.low;
   w.c1_eff_low=MathMin(MathMin(bar.open,bar.close),next_bar_open);
   w.c1_eff_high=MathMax(MathMax(bar.open,bar.close),next_bar_open);
   w.w2_need=WB5_W2Required(dir,bar);
   w.w2_count=0;
   w.w2_barrier=WB5_BackwardExtreme(dir,bar);
   w.w2_extreme=w.w2_barrier;
   w.w2_end_time=0;
   w.w3_c1_high=0.0;
   w.w3_c1_low=0.0;
   w.w3_eff_low=0.0;
   w.w3_eff_high=0.0;
   w.w3_c1_time=0;
   w.w3_need=0;
   w.w3_count=0;
   w.w3_barrier=0.0;
   w.w3_broken=false;
   w.w3_time=0;
   w.original_reference=0.0;
   w.original_reference_time=0;
   w.c1_hw_level=0.0;
   w.c1_hw_time=0;
   w.hw_time=0;
   w.hw_msc=0;
   w.sw_c1_level=0.0;
   w.sw_c1_time=0;
   g_wb5_waves[g_wb5_wave_count]=w;
   g_wb5_wave_count=n;
}

inline void WB5_AdvanceClosedBar(WB5Wave &w,const MqlRates &bar,
                                 const bool inside_previous,
                                 const double next_bar_open,
                                 const ulong next_tick_msc)
{
   if(w.stage!=WB5_W2 && w.stage!=WB5_W3) return;
   if(g_wb5_candle_index-w.first_index>(long)InpMaxBarsInWave)
   {
      w.stage=WB5_BAD;
      return;
   }
   if(w.stage==WB5_W2)
   {
      if(w.c1_time==bar.time) return;
      if(WB5_ForwardBreak(w.dir,WB5_ForwardExtreme(w.dir,bar),
                          (w.dir==DIR_UP ? w.c1_high : w.c1_low)))
      {
         w.stage=WB5_BAD;
         return;
      }
      const double ext=WB5_BackwardExtreme(w.dir,bar);
      const bool inside_c1=(bar.high<=w.c1_eff_high &&
                            bar.low>=w.c1_eff_low);
      if(!inside_previous && !inside_c1 &&
         WB5_IsOppositeStep(w.dir,bar) &&
         WB5_BackwardBreak(w.dir,ext,w.w2_barrier))
      {
         w.w2_count++;
         WB5V_Event("W2S"+IntegerToString(w.w2_count),w.dir,w.id,
                    bar.time,ext,next_tick_msc);
         if(w.w2_count>=w.w2_need)
         {
            g_wb5_w2_total++;
            WB5V_Event("C1",w.dir,w.id,w.c1_time,
                       (w.dir==DIR_UP ? w.c1_low:w.c1_high),0);
            WB5V_Event("W2",w.dir,w.id,bar.time,ext,next_tick_msc);
            w.stage=WB5_W3;
            w.w2_extreme=ext;
            w.w2_end_time=bar.time;
            w.w3_c1_high=bar.high;
            w.w3_c1_low=bar.low;
            w.w3_eff_low=MathMin(MathMin(bar.open,bar.close),next_bar_open);
            w.w3_eff_high=MathMax(MathMax(bar.open,bar.close),next_bar_open);
            w.w3_c1_time=bar.time;
            WB5V_Event("W3C1",w.dir,w.id,bar.time,
                       WB5_BackwardExtreme(w.dir,bar),next_tick_msc);
            w.w3_need=WB5_W3Required(w.dir,bar);
            w.w3_count=0;
            w.w3_barrier=WB5_ForwardExtreme(w.dir,bar);
            w.w3_broken=false;
         }
      }
      if(WB5_BackwardBreak(w.dir,ext,w.w2_barrier))
         w.w2_barrier=ext;
      return;
   }
   // W3 origin is the opposite wick extreme after W2. Until the origin is
   // frozen by completion, any deeper opposite wick resets directional count.
   const double back=WB5_BackwardExtreme(w.dir,bar);
   const double origin_back=(w.dir==DIR_UP ? w.w3_c1_low : w.w3_c1_high);
   if(WB5_BackwardBreak(w.dir,back,origin_back))
   {
      w.w3_c1_high=bar.high;
      w.w3_c1_low=bar.low;
      w.w3_eff_low=MathMin(MathMin(bar.open,bar.close),next_bar_open);
      w.w3_eff_high=MathMax(MathMax(bar.open,bar.close),next_bar_open);
      w.w3_c1_time=bar.time;
      WB5V_Event("W3C1",w.dir,w.id,bar.time,
                 WB5_BackwardExtreme(w.dir,bar),next_tick_msc);
      w.w3_need=WB5_W3Required(w.dir,bar);
      w.w3_count=0;
      w.w3_barrier=WB5_ForwardExtreme(w.dir,bar);
      w.w3_broken=false;
      return;
   }
   const double forward=WB5_ForwardExtreme(w.dir,bar);
   if(WB5_ForwardBreak(w.dir,forward,
                       (w.dir==DIR_UP ? w.c1_high : w.c1_low)))
      w.w3_broken=true; // wick beyond W2 C1, no body confirmation
   const bool inside_w3_c1=(bar.high<=w.w3_eff_high &&
                            bar.low>=w.w3_eff_low);
   if(!inside_previous && !inside_w3_c1 &&
      WB5_IsDirectionalStep(w.dir,bar) &&
      WB5_ForwardBreak(w.dir,forward,w.w3_barrier))
   {
      w.w3_count++;
      WB5V_Event("W3S"+IntegerToString(w.w3_count),w.dir,w.id,
                 bar.time,forward,next_tick_msc);
   }
   if(WB5_ForwardBreak(w.dir,forward,w.w3_barrier))
      w.w3_barrier=forward;
   if(w.w3_count>=w.w3_need && w.w3_broken)
      WB5_ConfirmPair(w,bar,next_tick_msc);
}

inline void WB5_CompactWaves()
{
   int write=0;
   for(int i=0;i<g_wb5_wave_count;i++)
   {
      if(g_wb5_waves[i].stage==WB5_BAD || g_wb5_waves[i].stage==WB5_DONE)
         continue;
      if(g_wb5_candle_index-g_wb5_waves[i].first_index>
         (long)InpMaxBarsInWave*3)
      {
         g_wb5_expired_count++;
         continue;
      }
      if(write!=i) g_wb5_waves[write]=g_wb5_waves[i];
      write++;
   }
   g_wb5_wave_count=write;
}

inline int T1_GetFiveSecondBarCount()
{
   return g_wb5_recent_count;
}
inline bool T1_GetFiveSecondBar(const int chronological_index,MqlRates &out)
{
   if(chronological_index<0 || chronological_index>=g_wb5_recent_count)
      return false;
   const int oldest=(g_wb5_recent_count==WB5_RECENT_BAR_CAPACITY ?
                     g_wb5_recent_next : 0);
   const int at=(oldest+chronological_index)%WB5_RECENT_BAR_CAPACITY;
   out=g_wb5_recent_bars[at];
   return true;
}
inline int T1_GetFiveSecondMTCCount()
{
   return g_wb5_mtc_count;
}
inline bool T1_GetFiveSecondMTC(const int index,Direction &dir,
                                ulong &tick_msc,datetime &candle_time,
                                string &reason)
{
   if(index<0 || index>=g_wb5_mtc_count) return false;
   dir=g_wb5_mtc[index].dir;
   tick_msc=g_wb5_mtc[index].tick_msc;
   candle_time=g_wb5_mtc[index].candle_time;
   reason=g_wb5_mtc[index].reason;
   return true;
}

inline void WB5_OnClosedBar(const MqlRates &bar,
                             const double next_bar_open,
                             const ulong next_tick_msc)
{
   g_wb5_candle_index++;
   WB5V_AddBar(bar);
   g_wb5_recent_bars[g_wb5_recent_next]=bar;
   g_wb5_recent_next=(g_wb5_recent_next+1)%WB5_RECENT_BAR_CAPACITY;
   if(g_wb5_recent_count<WB5_RECENT_BAR_CAPACITY)
      g_wb5_recent_count++;
   // The SAME mother-cluster inside skip policy as Bodies.mqh, streaming.
   bool inside_previous=false;
   if(g_wb5_previous_high>0.0)
   {
      const bool inside_last=(bar.high<=g_wb5_previous_high &&
                              bar.low>=g_wb5_previous_low);
      if(!g_wb5_cluster_on)
      {
         if(inside_last)
         {
            g_wb5_cluster_on=true;
            g_wb5_cluster_high=g_wb5_previous_high;
            g_wb5_cluster_low=g_wb5_previous_low;
            inside_previous=true;
         }
      }
      else if(bar.high<=g_wb5_cluster_high &&
              bar.low>=g_wb5_cluster_low)
         inside_previous=true;
      else
      {
         g_wb5_cluster_on=false;
         if(inside_last)
         {
            g_wb5_cluster_on=true;
            g_wb5_cluster_high=g_wb5_previous_high;
            g_wb5_cluster_low=g_wb5_previous_low;
            inside_previous=true;
         }
      }
   }
   for(int i=0;i<g_wb5_wave_count;i++)
      WB5_AdvanceClosedBar(g_wb5_waves[i],bar,inside_previous,
                            next_bar_open,next_tick_msc);
   WB5_CompactWaves();
   if(!g_wb5_data_error)
   {
      WB5_NewW2Seed(DIR_UP,bar,next_bar_open);
      WB5_NewW2Seed(DIR_DOWN,bar,next_bar_open);
   }
   g_wb5_previous_high=bar.high;
   g_wb5_previous_low=bar.low;
}

// Visual T only on M1. Historical SRs are stored independently from current
// Coordinator permission and are replayed through M1 chronology after C4.
inline void T1_DrawFinalT(const WB5StrongRange &sr,const int ordinal)
{
   if(!Markers_ShouldRender() || WB_RuntimeTF()!=PERIOD_M1) return;
   const datetime minute=(datetime)((long)(sr.tick_msc/60000)*60);
   const string name=__ScanPrefix()+"WB5_T_"+
                     IntegerToString((long)sr.tick_msc)+"_"+
                     IntegerToString(sr.wave_id)+"_"+
                     WB5_DirectionName(sr.dir);
   if(ObjectFind(0,name)!=-1) return;
   MqlRates one[];
   double price=0.0;
   if(CopyRates(WB_ActiveSymbol(),PERIOD_M1,minute,1,one)==1)
   {
      double pt=SymbolInfoDouble(WB_ActiveSymbol(),SYMBOL_POINT);
      if(pt<=0.0) pt=_Point;
      const double offset=MathMax(10.0*pt,(one[0].high-one[0].low)*0.18);
      price=(sr.dir==DIR_UP ? one[0].low-offset*(ordinal+1) :
                                one[0].high+offset*(ordinal+1));
   }
   if(price<=0.0) return;
   if(!ObjectCreate(0,name,OBJ_TEXT,0,minute,price)) return;
   ObjectSetString(0,name,OBJPROP_TEXT,"T");
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,10);
   ObjectSetInteger(0,name,OBJPROP_COLOR,(sr.dir==DIR_UP ? clrLime : clrTomato));
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_CENTER);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetString(0,name,OBJPROP_TOOLTIP,
                   "5s Strong Range / T "+WB5_DirectionName(sr.dir)+
                   " | SW tick_msc="+IntegerToString((long)sr.tick_msc)+
                   " | 5s candle="+TimeToString(sr.candle_time,TIME_DATE|TIME_SECONDS)+
                   " | wave="+IntegerToString(sr.wave_id)+
                   " | MTC epoch="+IntegerToString(sr.mtc_epoch));
}

inline void T1_EmitRange(const int index)
{
   if(index<0 || index>=WB5_RangeCount()) return;
   if(!g_t1_ready) return;
   const bool is_native=(InpFiveSecondSignalSource==WB5_SIGNAL_NATIVE);
   if(is_native && !WB5_IsNativeReady()) return;
   const WB5StrongRange sr=(is_native ?
                           g_wb5_native_sr[index] : g_wb5_sr[index]);
   if(sr.emitted) return;
   if(sr.dir!=g_t1_direction || sr.tick_msc<g_t1_ready_msc) return;
   const int n=g_t1_event_count+1;
   if(ArrayResize(g_t1_events,n)!=n) return;
   T1TriggerEvent e;
   e.candidate_id=sr.wave_id;
   e.parent_candidate_id=0;
   e.generation=g_t1_generation;
   e.direction=sr.dir;
   e.trigger_time=(datetime)((long)(sr.tick_msc/60000)*60);
   e.trigger_msc=sr.tick_msc;
   e.validation_level=0.0;
   e.pullback_start_level=0.0;
   e.pullback_extreme=sr.sw_c1_level;
   e.final_trigger_level=sr.hw_c1_level;
   e.completion_path=(is_native ? "FIVE_SECOND_NATIVE_STRONG_RANGE" :
                                  "FIVE_SECOND_TICK_STRONG_RANGE");
   e.c1_hw_reference=sr.hw_c1_level;
   e.opposite_reference=0.0;
   g_t1_events[g_t1_event_count]=e;
   g_t1_event_count=n;
   if(is_native) g_wb5_native_sr[index].emitted=true;
   else g_wb5_sr[index].emitted=true;
   int ordinal=0;
   for(int i=0;i<n-1;i++)
      if(g_t1_events[i].trigger_time==e.trigger_time &&
         g_t1_events[i].direction==e.direction) ordinal++;
   T1_DrawFinalT(sr,ordinal);
   WB5V_Event("T",sr.dir,sr.wave_id,sr.candle_time,sr.hw_c1_level,sr.tick_msc);
   if(g_once && Markers_ShouldRender()) ChartRedraw(0);
   if(InpDebugPrints)
      Print("[WB5-T1] TRIGGER ",WB5_DirectionName(sr.dir),
            " generation=",g_t1_generation," wave=",sr.wave_id,
            " sw_tick_msc=",sr.tick_msc,
            " M1=",TimeToString(e.trigger_time,TIME_DATE|TIME_MINUTES));
}

inline void WB5_OnStrongRange(WB5Wave &w,const ulong msc)
{
   if(w.stage!=WB5_SW) return;
   w.stage=WB5_DONE;
   g_wb5_sw_total++;
   const int n=g_wb5_sr_count+1;
   if(ArrayResize(g_wb5_sr,n)!=n)
   {
      g_wb5_data_error=true;
      return;
   }
   WB5StrongRange sr;
   sr.wave_id=w.id;
   sr.dir=w.dir;
   sr.candle_time=(datetime)((long)(msc/5000)*5);
   sr.tick_msc=msc;
   sr.hw_c1_level=w.c1_hw_level;
   sr.sw_c1_level=w.sw_c1_level;
   sr.mtc_epoch=g_wb5_trend.epoch;
   sr.emitted=false;
   g_wb5_sr[g_wb5_sr_count]=sr;
   g_wb5_sr_count=n;
   WB5V_Event("SR",w.dir,w.id,sr.candle_time,sr.hw_c1_level,msc,
              w.c1_hw_time,w.sw_c1_level);
   // First reverse-pullback SR can itself switch the micro trend, but the
   // original directional Strong Range still has its own market event.
   if(g_wb5_trend.active && g_wb5_trend.dir!=w.dir &&
      g_wb5_trend.opposite_pair_count>=1)
      WB5_MTCEvent(w.dir,msc,"FIRST_PULLBACK_STRONG_RANGE");
   // This is called on live ticks too. No 5s chart or marker is created.
   if(g_wb5_history_complete && !g_wb5_data_error &&
      InpFiveSecondSignalSource==WB5_SIGNAL_TICK)
      T1_EmitRange(n-1);
}

inline void WB5_ProcessWick(const double price,const ulong msc)
{
   if(price<=0.0 || g_wb5_data_error) return;
   if(g_wb5_trend.active && g_wb5_trend.special_armed &&
      g_wb5_trend.reference>0.0 &&
      WB5_BackwardBreak(g_wb5_trend.dir,price,g_wb5_trend.reference))
   {
      WB5_MTCEvent(WB5_Opposite(g_wb5_trend.dir),msc,
                   "HW_REFERENCE_WICK_BREAK");
   }
   for(int i=0;i<g_wb5_wave_count;i++)
   {
      if(g_wb5_waves[i].stage==WB5_HW)
      {
         WB5Wave w=g_wb5_waves[i];
         if(WB5_BackwardBreak(w.dir,price,w.w2_extreme))
         {
            w.stage=WB5_SW;
            w.hw_time=(datetime)((long)(msc/5000)*5);
            w.hw_msc=msc;
            w.sw_c1_level=price;
            w.sw_c1_time=(datetime)((long)(msc/5000)*5);
            g_wb5_hw_total++;
            WB5V_Event("HW",w.dir,w.id,w.hw_time,price,msc);
            if(g_wb5_trend.active && g_wb5_trend.dir==w.dir &&
               g_wb5_trend.reference>0.0)
               g_wb5_trend.special_armed=true;
         }
         else if(WB5_ForwardBreak(w.dir,price,w.c1_hw_level))
         {
            w.c1_hw_level=price;
            w.c1_hw_time=(datetime)((long)(msc/5000)*5);
         }
         g_wb5_waves[i]=w;
      }
      else if(g_wb5_waves[i].stage==WB5_SW)
      {
         if(WB5_BackwardBreak(g_wb5_waves[i].dir,price,
                              g_wb5_waves[i].sw_c1_level))
         {
            g_wb5_waves[i].sw_c1_level=price;
            g_wb5_waves[i].sw_c1_time=(datetime)((long)(msc/5000)*5);
         }
         if(WB5_ForwardBreak(g_wb5_waves[i].dir,price,
                             g_wb5_waves[i].c1_hw_level))
            WB5_OnStrongRange(g_wb5_waves[i],msc);
      }
   }
}

inline void WB5_FeedTick(const MqlTick &tick)
{
   if(g_wb5_data_error) return;
   const double price=WB5_TickPrice(tick);
   if(price<=0.0 || tick.time_msc<=0) return;
   const ulong msc=(ulong)tick.time_msc;
   if(g_wb5_have_tick && msc<g_wb5_last_tick_msc)
   {
      g_wb5_data_error=true; // chronology corruption, never invent SR
      return;
   }
   if(g_wb5_have_tick && msc==g_wb5_last_tick_msc)
      g_wb5_last_equal_ticks++;
   else
      g_wb5_last_equal_ticks=1;
   if(!g_wb5_have_tick) g_wb5_first_tick_msc=msc;
   g_wb5_last_tick_msc=msc;
   g_wb5_have_tick=true;
   const datetime bucket=(datetime)((long)(msc/5000)*5);
   if(g_wb5_has_bar && bucket>g_wb5_bar.time)
   {
      WB5_OnClosedBar(g_wb5_bar,price,msc);
      g_wb5_has_bar=false;
   }
   if(!g_wb5_has_bar)
   {
      g_wb5_bar.time=bucket;
      g_wb5_bar.open=price;
      g_wb5_bar.high=price;
      g_wb5_bar.low=price;
      g_wb5_bar.close=price;
      g_wb5_bar.tick_volume=1;
      g_wb5_bar.real_volume=0;
      g_wb5_bar.spread=0;
      g_wb5_has_bar=true;
   }
   else
   {
      if(price>g_wb5_bar.high) g_wb5_bar.high=price;
      if(price<g_wb5_bar.low) g_wb5_bar.low=price;
      g_wb5_bar.close=price;
      g_wb5_bar.tick_volume++;
   }
   g_wb5_bar_last_msc=msc;
   WB5_ProcessWick(price,msc);
}

inline bool WB5_LoadTickBlock(const string sym,const ulong from_msc,
                              const ulong to_msc,const bool overlap)
{
   MqlTick block[];
   int copied=-1;
   int error_code=0;
   for(int retry=0;retry<3;retry++)
   {
      ResetLastError();
      copied=CopyTicksRange(sym,block,COPY_TICKS_ALL,from_msc,to_msc);
      error_code=GetLastError();
      if(copied>=0) break;
      Sleep(80);
   }
   if(copied<0)
   {
      Print("[WB5-DATA] INCOMPLETE tick block ",sym,
            " from=",from_msc," to=",to_msc," err=",error_code);
      g_wb5_data_error=true;
      return false;
   }
   int skip_equal=0;
   const ulong old_msc=g_wb5_last_tick_msc;
   const int old_equal=g_wb5_last_equal_ticks;
   for(int i=0;i<copied;i++)
   {
      // MqlTick.time_msc is signed; normalize only valid timestamps.
      if(block[i].time_msc<=0)
      {
         g_wb5_ignored_ticks++;
         continue;
      }
      const ulong tick_msc=(ulong)block[i].time_msc;
      if(overlap && g_wb5_have_tick &&
         tick_msc==old_msc &&
         skip_equal<old_equal)
      {
         skip_equal++;
         continue;
      }
      if(g_wb5_have_tick && tick_msc<g_wb5_last_tick_msc)
      {
         g_wb5_ignored_ticks++;
         continue;
      }
      WB5_FeedTick(block[i]);
      if(g_wb5_data_error) return false;
   }
   return true;
}

// Complete chronological reconstruction to the END of the last closed M1
// minute. A small bounded tick request prevents large unbounded allocations;
// the entire chronology is streamed through the same engine, with wave state
// and event history persisting across chunk boundaries.
inline bool T1_BuildFiveSecondHistory(const string sym,const datetime from,
                                      const datetime last_closed_m1)
{
   if(from<=0 || last_closed_m1<from) return false;
   const datetime required_to=last_closed_m1+60;
   const ulong finish=(ulong)((long)required_to)*1000-1;
   const bool compatible=(g_wb5_history_complete && !g_wb5_data_error &&
                          g_wb5_symbol==sym && g_wb5_history_from==from);
   if(compatible && g_wb5_history_to>=required_to)
   {
      T1_RefreshNativeArchive();
      return true;
   }

   ulong cursor=(ulong)((long)from)*1000;
   if(!compatible)
   {
      WB5_ResetWorld();
      g_wb5_symbol=sym;
      g_wb5_history_from=from;
      if(!WB5V_Begin(sym,from,InpEnableFiveSecondVisual))
      {
         Print("[WB5-VIS] Custom chart unavailable. Native T signals fail closed.");
         if(InpFiveSecondSignalSource==WB5_SIGNAL_NATIVE)
         {
            g_wb5_data_error=true;
            return false;
         }
      }
   }
   else
   {
      // After a complete historical minute, the final virtual bar was
      // already closed. Restarting from last_tick_msc would manufacture a
      // second copy of that finished bar. Continue at the exact boundary.
      cursor=(ulong)((long)g_wb5_history_to)*1000;
      if(g_wb5_have_tick && g_wb5_last_tick_msc>=finish)
      {
         g_wb5_history_to=required_to;
         T1_RefreshNativeArchive();
         return true;
      }
      // An already polled LIVE partial bar belongs to a later bucket.
      // Do not refeed its ticks; it will close when subsequent ticks arrive.
      if(g_wb5_have_tick && g_wb5_last_tick_msc>=cursor)
         cursor=g_wb5_last_tick_msc;
   }

   g_wb5_history_complete=false; // only replay Coordinator after full backfill
   bool overlap=(compatible && g_wb5_have_tick &&
                 cursor==g_wb5_last_tick_msc);
   while(cursor<=finish)
   {
      ulong stop=cursor+(ulong)WB5_TICK_BLOCK_SECONDS*1000-1;
      if(stop<cursor || stop>finish) stop=finish;
      if(!WB5_LoadTickBlock(sym,cursor,stop,overlap)) break;
      overlap=false;
      if(stop==finish) break;
      cursor=stop+1;
   }
   if(!g_wb5_data_error && g_wb5_has_bar &&
      (ulong)((long)g_wb5_bar.time+5)*1000<=finish+1)
   {
      WB5_OnClosedBar(g_wb5_bar,g_wb5_bar.close,finish+1);
      g_wb5_has_bar=false;
   }
   const ulong requested=(ulong)((long)from)*1000;
   if(g_wb5_have_tick && g_wb5_first_tick_msc>
      requested+(ulong)4*86400*1000)
   {
      Print("[WB5-DATA] EARLY HISTORY MISSING requested=",
            TimeToString(from,TIME_DATE|TIME_SECONDS),
            " first_tick_msc=",g_wb5_first_tick_msc);
      g_wb5_data_error=true;
   }
   if(!g_wb5_have_tick)
      Print("[WB5-DATA] No real ticks available in requested historical window.");
   g_wb5_history_to=required_to;
   g_wb5_history_complete=(!g_wb5_data_error && g_wb5_have_tick);
   WB5V_Flush();
   if(g_wb5_history_complete) T1_RefreshNativeArchive();
   Print("[WB5-AUDIT] symbol=",sym,
         " from=",TimeToString(from,TIME_DATE|TIME_SECONDS),
         " to=",TimeToString(g_wb5_history_to,TIME_DATE|TIME_SECONDS),
         " incremental=",(compatible?"true":"false"),
         " complete=",(g_wb5_history_complete?"true":"false"),
         " 5s_bars=",g_wb5_candle_index,
         " W2=",g_wb5_w2_total," W3=",g_wb5_w3_total,
         " HW=",g_wb5_hw_total," SW=",g_wb5_sw_total,
         " MTC=",g_wb5_mtc_count,
         " strong_ranges=",g_wb5_sr_count,
         " ignored_ticks=",g_wb5_ignored_ticks,
         " expired_structures=",g_wb5_expired_count);
   return g_wb5_history_complete;
}

inline void T1_ProcessBar(const string sym,const ENUM_TIMEFRAMES tf,
                          const MqlRates &rates[],const int n,const int i)
{
   if(tf!=PERIOD_M1 || !g_wb5_history_complete ||
      !g_t1_ready || i<0 || i>=n ||
      sym!=g_wb5_symbol) return;
   const datetime minute=rates[i].time;
   if(minute<g_t1_ready_time || minute<=g_t1_last_bar_time) return;
   g_t1_last_bar_time=minute;
   const ulong end_ms=(ulong)((long)minute+60)*1000;
   const ulong begin_ms=(ulong)((long)minute)*1000;
   // A monotonic historical cursor could be used, but a binary seek also
   // survives recursive W2/W3 replays and new child attempts deterministically.
   int left=0,right=WB5_RangeCount();
   while(left<right)
   {
      const int mid=(left+right)/2;
      const ulong when=(InpFiveSecondSignalSource==WB5_SIGNAL_NATIVE ?
                        g_wb5_native_sr[mid].tick_msc : g_wb5_sr[mid].tick_msc);
      if(when<begin_ms) left=mid+1;
      else right=mid;
   }
   for(int j=left;j<WB5_RangeCount();j++)
   {
      const ulong when=(InpFiveSecondSignalSource==WB5_SIGNAL_NATIVE ?
                        g_wb5_native_sr[j].tick_msc : g_wb5_sr[j].tick_msc);
      if(when>=end_ms) break;
      T1_EmitRange(j);
   }
}

// Replay every cached SR in a coordinator-authorized interval. This is also
// called just BEFORE a reset, so bars skipped by a recursive M1 market scan
// cannot silently drop valid five-second triggers. The upper bound is
// exclusive; unknown intraminute reset times conservatively exclude that bar.
inline void T1_FlushAllowedRanges(const ulong exclusive_end_msc)
{
   if(!g_t1_ready || !g_wb5_history_complete) return;
   for(int i=0;i<WB5_RangeCount();i++)
   {
      const ulong when=(InpFiveSecondSignalSource==WB5_SIGNAL_NATIVE ?
                        g_wb5_native_sr[i].tick_msc : g_wb5_sr[i].tick_msc);
      if(when<g_t1_ready_msc) continue;
      if(when>=exclusive_end_msc) break;
      T1_EmitRange(i);
   }
}

inline void T1_DeleteTriggerMarkers()
{
   if(!Markers_ShouldRender()) return;
   const string prefix=__ScanPrefix()+"WB5_T_";
   for(int i=ObjectsTotal(0,0,-1)-1;i>=0;i--)
   {
      const string name=ObjectName(0,i,0,-1);
      if(StringFind(name,prefix)==0) ObjectDelete(0,name);
   }
}

inline bool WB5_EventLater(const T1TriggerEvent &a,const T1TriggerEvent &b)
{
   if(a.trigger_msc!=b.trigger_msc) return a.trigger_msc>b.trigger_msc;
   return a.candidate_id>b.candidate_id;
}

inline void WB5_SiftEventHeap(int root,const int end)
{
   while(root*2+1<=end)
   {
      int child=root*2+1;
      int swap_at=root;
      if(WB5_EventLater(g_t1_events[child],g_t1_events[swap_at]))
         swap_at=child;
      if(child+1<=end &&
         WB5_EventLater(g_t1_events[child+1],g_t1_events[swap_at]))
         swap_at=child+1;
      if(swap_at==root) return;
      T1TriggerEvent temp=g_t1_events[root];
      g_t1_events[root]=g_t1_events[swap_at];
      g_t1_events[swap_at]=temp;
      root=swap_at;
   }
}

inline void T1_SortTriggerEvents()
{
   if(g_t1_event_count<2) return;
   for(int start=(g_t1_event_count-2)/2;start>=0;start--)
      WB5_SiftEventHeap(start,g_t1_event_count-1);
   for(int end=g_t1_event_count-1;end>0;end--)
   {
      T1TriggerEvent temp=g_t1_events[end];
      g_t1_events[end]=g_t1_events[0];
      g_t1_events[0]=temp;
      WB5_SiftEventHeap(0,end-1);
   }
}

// Polling COPY_TICKS_ALL from the last processed millisecond avoids missing
// price updates while the EA's OnTick handler itself is busy. Repeated ticks
// at exactly the same millisecond are deduplicated by ordinal, not by price.
inline void T1_PollFiveSecondLive()
{
   if(WB_RuntimeTF()!=PERIOD_M1 || !g_wb5_history_complete ||
      g_wb5_data_error || g_wb5_symbol=="" || !g_wb5_have_tick)
      return;
   MqlTick latest;
   if(!SymbolInfoTick(g_wb5_symbol,latest) || latest.time_msc<=0) return;
   const ulong until=(ulong)latest.time_msc;
   if(until<g_wb5_last_tick_msc) return;
   ulong from=g_wb5_last_tick_msc;
   while(from<=until)
   {
      ulong stop=from+(ulong)WB5_TICK_BLOCK_SECONDS*1000-1;
      if(stop<from || stop>until) stop=until;
      if(!WB5_LoadTickBlock(g_wb5_symbol,from,stop,true)) return;
      if(stop==until) break;
      from=stop+1;
   }
   if(g_wb5_has_bar) WB5V_ShowBuilding(g_wb5_bar,g_wb5_last_tick_msc);
}

#endif // WAVEBOT_TRIGGER_TYPE1_MQH
