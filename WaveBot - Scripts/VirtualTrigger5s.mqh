#ifndef WAVEBOT_VIRTUAL_TRIGGER_5S_MQH
#define WAVEBOT_VIRTUAL_TRIGGER_5S_MQH

// Independent real-tick 5-second engine. Empty slots are never materialized.

struct WB5Bar
{
   long slot_msc,first_tick_msc,last_tick_msc;
   double open,high,low,close;
   int ticks;
   bool inside_cluster;
};
struct WB5RangeEvent
{
   bool emitted;
   Direction direction;
   long time_msc,hw_time_msc,sw_time_msc;
   int w2_index,w3_index;
   double top,bottom;
};
struct WB5MtcEvent
{
   Direction direction;
   long time_msc;
};
struct WB5Cycle
{
   bool active;
   Direction direction;
   int w2_c1,w2_end,w3_c1,w3_end,hw_index,sw_index;
   long hw_time_msc,sw_time_msc;
   bool w3_mtc_counted;
};

static string        g_wb5_symbol="";
static string        g_wb5_instance_key="runtime";
static bool          g_wb5_active=false;
static long          g_wb5_last_tick_msc=0,g_wb5_slot_msc=-1;
static WB5Bar        g_wb5_current,g_wb5_bars[];
static int            g_wb5_bar_count=0;
static WB5Cycle      g_wb5_up,g_wb5_down;
static WB5RangeEvent g_wb5_ranges[];
static int            g_wb5_range_count=0;
static WB5MtcEvent    g_wb5_mtc_events[];
static int            g_wb5_mtc_count=0;
static bool           g_wb5_ready=false;
static Direction      g_wb5_ready_direction=DIR_UP;
static long           g_wb5_ready_msc=0,g_wb5_restart_msc=0;
static string         g_wb5_generation="";
static bool           g_wb5_regime_valid=false;
static Direction      g_wb5_regime_direction=DIR_UP;
static int            g_wb5_opposite_w3_count=0;
static bool           g_wb5_rebuilding=false;
static string         g_wb5_history_symbol="";
static long           g_wb5_history_from_msc=0,g_wb5_history_to_msc=0;
static bool            g_wb5_inside_cluster=false;
static double          g_wb5_mother_high=0.0,g_wb5_mother_low=0.0;

#define WB5_SECONDS_MSC 5000
#define WB5_MAX_BARS 24000

inline string WB5_SafeName(string s)
{
   StringReplace(s,"/","_"); StringReplace(s,"\\","_");
   StringReplace(s,".","_"); StringReplace(s,"#","_"); return s;
}
inline string WB5_LogFile(){return "WaveBot_5S_TRIGGER_"+WB5_SafeName(g_wb5_symbol)+"_"+g_wb5_instance_key+".csv";}
inline string WB5_RawFile(){return "WaveBot_5S_TRIGGER_"+WB5_SafeName(g_wb5_symbol)+"_"+g_wb5_instance_key+".log";}

inline void WB5_Log(const string kind,const Direction dir,const long time_msc,
                    const string source_ref,const long ready_msc=0,const long sr_msc=0)
{
   if(g_wb5_symbol=="") return;
   int h=FileOpen(WB5_LogFile(),FILE_COMMON|FILE_CSV|FILE_READ|FILE_WRITE|FILE_SHARE_READ|FILE_SHARE_WRITE|FILE_ANSI,',');
   if(h!=INVALID_HANDLE)
   {
      if(FileSize(h)==0) FileWrite(h,"event_type","symbol","direction","generation","market_time_msc","source_ref","ready_time_msc","strong_range_time_msc");
      FileSeek(h,0,SEEK_END);
      FileWrite(h,kind,g_wb5_symbol,(dir==DIR_UP?"UP":"DOWN"),g_wb5_generation,(string)time_msc,source_ref,(string)ready_msc,(string)sr_msc);
      FileFlush(h); FileClose(h);
   }
   int r=FileOpen(WB5_RawFile(),FILE_COMMON|FILE_TXT|FILE_READ|FILE_WRITE|FILE_SHARE_READ|FILE_SHARE_WRITE|FILE_ANSI);
   if(r!=INVALID_HANDLE)
   {
      FileSeek(r,0,SEEK_END);
      FileWriteString(r,kind+" symbol="+g_wb5_symbol+" direction="+(dir==DIR_UP?"UP":"DOWN")+" generation="+g_wb5_generation+" market_time_msc="+(string)time_msc+" source_ref="+source_ref+" ready_time_msc="+(string)ready_msc+" strong_range_time_msc="+(string)sr_msc+"\r\n");
      FileFlush(r); FileClose(r);
   }
}

inline void WB5_ResetCycle(WB5Cycle &c,const Direction d)
{
   c.active=false; c.direction=d; c.w2_c1=-1; c.w2_end=-1; c.w3_c1=-1; c.w3_end=-1; c.hw_index=-1; c.sw_index=-1; c.hw_time_msc=0; c.sw_time_msc=0; c.w3_mtc_counted=false;
}
inline void WB5_Reset(const string sym)
{
   g_wb5_symbol=sym; g_wb5_active=(sym!="");
   long chart_id=ChartID();
   g_wb5_instance_key=(chart_id>0 ? (string)chart_id : "runtime");
   g_wb5_last_tick_msc=0; g_wb5_slot_msc=-1; g_wb5_bar_count=0; ArrayResize(g_wb5_bars,0);
   g_wb5_range_count=0; ArrayResize(g_wb5_ranges,0); g_wb5_mtc_count=0; ArrayResize(g_wb5_mtc_events,0); WB5_ResetCycle(g_wb5_up,DIR_UP); WB5_ResetCycle(g_wb5_down,DIR_DOWN);
   g_wb5_ready=false; g_wb5_ready_msc=0; g_wb5_restart_msc=0; g_wb5_generation=""; g_wb5_regime_valid=false; g_wb5_regime_direction=DIR_UP; g_wb5_opposite_w3_count=0;
   g_wb5_inside_cluster=false; g_wb5_mother_high=0.0; g_wb5_mother_low=0.0;
   WB5_Log("5S_ENGINE_STARTED",DIR_UP,0,"real_tick_engine"); WB5_Log("NO_SYNTHETIC_BAR",DIR_UP,0,"empty_slots_are_skipped");
}

inline void WB5_RecordMtcFromW3(const Direction d,const long time_msc)
{
   if(time_msc<=0) return;
   if(!g_wb5_regime_valid){g_wb5_regime_valid=true;g_wb5_regime_direction=d;g_wb5_opposite_w3_count=0;return;}
   if(d==g_wb5_regime_direction){g_wb5_opposite_w3_count=0;return;}
   ++g_wb5_opposite_w3_count;
   if(g_wb5_opposite_w3_count<2) return;
   for(int i=0;i<g_wb5_mtc_count;i++) if(g_wb5_mtc_events[i].direction==d && g_wb5_mtc_events[i].time_msc==time_msc) return;
   int p=g_wb5_mtc_count; ArrayResize(g_wb5_mtc_events,p+1); g_wb5_mtc_events[p].direction=d; g_wb5_mtc_events[p].time_msc=time_msc; g_wb5_mtc_count++;
   if(!g_wb5_rebuilding) WB5_Log("MTC_5S",d,time_msc,"second_opposite_W3",0,0);
   g_wb5_regime_direction=d; g_wb5_opposite_w3_count=0;
}

// The effective body belongs to the wave's C1.  The following candle's open
// extends C1 for gap handling; the candidate candle is only tested against
// that fixed C1 reference.  Keeping this reference fixed is required by the
// Wave2/Wave3 count rules and prevents each candidate from redefining its own
// skip region.
inline bool WB5_InsideEffectiveBody(const WB5Bar &candidate,const WB5Bar &c1,const WB5Bar &next)
{
   double hi=MathMax(c1.open,c1.close),lo=MathMin(c1.open,c1.close);
   if(next.open>hi) hi=next.open;
   if(next.open<lo) lo=next.open;
   return (candidate.high<=hi && candidate.low>=lo);
}

inline void WB5_AssignInsideFlag(WB5Bar &bar)
{
   bar.inside_cluster=false;
   if(g_wb5_bar_count<=0) return;
   const WB5Bar prev=g_wb5_bars[g_wb5_bar_count-1];
   if(!g_wb5_inside_cluster)
   {
      if(bar.high<=prev.high && bar.low>=prev.low)
      {
         g_wb5_mother_high=prev.high; g_wb5_mother_low=prev.low;
         g_wb5_inside_cluster=true; bar.inside_cluster=true;
      }
      return;
   }
   if(bar.high<=g_wb5_mother_high && bar.low>=g_wb5_mother_low)
   { bar.inside_cluster=true; return; }
   g_wb5_inside_cluster=false;
   if(bar.high<=prev.high && bar.low>=prev.low)
   {
      g_wb5_mother_high=prev.high; g_wb5_mother_low=prev.low;
      g_wb5_inside_cluster=true; bar.inside_cluster=true;
   }
}

inline bool WB5_FindW2Up(const int s,const int n,int &e)
{
   if(s<0 || s>=n-1) return false; int need=(g_wb5_bars[s].close<g_wb5_bars[s].open?2:3),found=0; double barrier=g_wb5_bars[s].low;
   const WB5Bar c1_next=(s+1<n?g_wb5_bars[s+1]:g_wb5_bars[s]);
   for(int j=s+1;j<n && j-s<=InpMaxBarsInWave;j++)
   { if(g_wb5_bars[j].inside_cluster){barrier=MathMin(barrier,g_wb5_bars[j].low);continue;} if(g_wb5_bars[j].high>g_wb5_bars[s].high)return false; if(WB5_InsideEffectiveBody(g_wb5_bars[j],g_wb5_bars[s],c1_next)){barrier=MathMin(barrier,g_wb5_bars[j].low);continue;} if(g_wb5_bars[j].close>=g_wb5_bars[j].open){barrier=MathMin(barrier,g_wb5_bars[j].low);continue;} if(g_wb5_bars[j].low<barrier){barrier=g_wb5_bars[j].low;if(++found>=need){e=j;return true;}} }
   return false;
}
inline bool WB5_FindW2Down(const int s,const int n,int &e)
{
   if(s<0 || s>=n-1) return false; int need=(g_wb5_bars[s].close>g_wb5_bars[s].open?2:3),found=0; double barrier=g_wb5_bars[s].high;
   const WB5Bar c1_next=(s+1<n?g_wb5_bars[s+1]:g_wb5_bars[s]);
   for(int j=s+1;j<n && j-s<=InpMaxBarsInWave;j++)
   { if(g_wb5_bars[j].inside_cluster){barrier=MathMax(barrier,g_wb5_bars[j].high);continue;} if(g_wb5_bars[j].low<g_wb5_bars[s].low)return false; if(WB5_InsideEffectiveBody(g_wb5_bars[j],g_wb5_bars[s],c1_next)){barrier=MathMax(barrier,g_wb5_bars[j].high);continue;} if(g_wb5_bars[j].close<=g_wb5_bars[j].open){barrier=MathMax(barrier,g_wb5_bars[j].high);continue;} if(g_wb5_bars[j].high>barrier){barrier=g_wb5_bars[j].high;if(++found>=need){e=j;return true;}} }
   return false;
}
inline bool WB5_FindW3Up(const int s,const int n,int &e)
{
   if(s<0 || s>=n-1) return false; int need=(g_wb5_bars[s].close>g_wb5_bars[s].open?2:3),found=0; double barrier=g_wb5_bars[s].high;
   const WB5Bar c1_next=(s+1<n?g_wb5_bars[s+1]:g_wb5_bars[s]);
   for(int j=s+1;j<n && j-s<=InpMaxBarsInWave;j++)
   { if(g_wb5_bars[j].inside_cluster){barrier=MathMax(barrier,g_wb5_bars[j].high);continue;} if(g_wb5_bars[j].low<g_wb5_bars[s].low)return false; if(WB5_InsideEffectiveBody(g_wb5_bars[j],g_wb5_bars[s],c1_next)){barrier=MathMax(barrier,g_wb5_bars[j].high);continue;} if(g_wb5_bars[j].close<=g_wb5_bars[j].open){barrier=MathMax(barrier,g_wb5_bars[j].high);continue;} if(g_wb5_bars[j].high>barrier){barrier=g_wb5_bars[j].high;if(++found>=need){e=j;return true;}} }
   return false;
}
inline bool WB5_FindW3Down(const int s,const int n,int &e)
{
   if(s<0 || s>=n-1) return false; int need=(g_wb5_bars[s].close<g_wb5_bars[s].open?2:3),found=0; double barrier=g_wb5_bars[s].low;
   const WB5Bar c1_next=(s+1<n?g_wb5_bars[s+1]:g_wb5_bars[s]);
   for(int j=s+1;j<n && j-s<=InpMaxBarsInWave;j++)
   { if(g_wb5_bars[j].inside_cluster){barrier=MathMin(barrier,g_wb5_bars[j].low);continue;} if(g_wb5_bars[j].high>g_wb5_bars[s].high)return false; if(WB5_InsideEffectiveBody(g_wb5_bars[j],g_wb5_bars[s],c1_next)){barrier=MathMin(barrier,g_wb5_bars[j].low);continue;} if(g_wb5_bars[j].close>=g_wb5_bars[j].open){barrier=MathMin(barrier,g_wb5_bars[j].low);continue;} if(g_wb5_bars[j].low<barrier){barrier=g_wb5_bars[j].low;if(++found>=need){e=j;return true;}} }
   return false;
}
inline int WB5_ExtremeIndex(const int from,const int to,const Direction d)
{
   int b=from; for(int i=from+1;i<=to;i++) if((d==DIR_UP&&g_wb5_bars[i].low<g_wb5_bars[b].low)||(d==DIR_DOWN&&g_wb5_bars[i].high>g_wb5_bars[b].high)) b=i; return b;
}

inline void WB5_EmitTriggerForRange(WB5RangeEvent &e)
{
   if(e.emitted||!g_wb5_ready||e.direction!=g_wb5_ready_direction||e.time_msc<=g_wb5_ready_msc||e.time_msc<=g_wb5_restart_msc) return;
   WB5_Log("TRIGGER_DETECTED",e.direction,e.time_msc,"post_ready_strong_range",g_wb5_ready_msc,e.time_msc);
   e.emitted=true;
   if(Markers_ShouldRender())
   {
      datetime t=(datetime)(e.time_msc/1000);
      int shift=iBarShift(g_wb5_symbol,PERIOD_M1,t,false);
      if(shift>=0)
      {
         double y=(e.direction==DIR_UP?iLow(g_wb5_symbol,PERIOD_M1,shift)-5*_Point:iHigh(g_wb5_symbol,PERIOD_M1,shift)+5*_Point);
         MarkCandleText("T_5S_"+(string)e.time_msc,t,y,"T",(e.direction==DIR_UP?clrLimeGreen:clrOrangeRed));
      }
   }
}

inline void WB5_EmitStrongRange(const Direction d,WB5Cycle &c)
{
   if(c.w3_c1<0||c.hw_index<0||c.sw_index<0) return;
   for(int q=0;q<g_wb5_range_count;q++)
      if(g_wb5_ranges[q].direction==d && g_wb5_ranges[q].time_msc==c.sw_time_msc)
      {
         WB5_ResetCycle(c,d);
         return;
      }
   int p=g_wb5_range_count; ArrayResize(g_wb5_ranges,p+1);
   g_wb5_ranges[p].emitted=false;
   g_wb5_ranges[p].direction=d; g_wb5_ranges[p].time_msc=c.sw_time_msc; g_wb5_ranges[p].hw_time_msc=c.hw_time_msc; g_wb5_ranges[p].sw_time_msc=c.sw_time_msc; g_wb5_ranges[p].w2_index=c.w2_c1; g_wb5_ranges[p].w3_index=c.w3_c1;
   g_wb5_ranges[p].top=(d==DIR_UP?g_wb5_bars[c.hw_index].high:g_wb5_bars[c.w3_c1].high); g_wb5_ranges[p].bottom=(d==DIR_UP?g_wb5_bars[c.w3_c1].low:g_wb5_bars[c.hw_index].low); g_wb5_range_count++;
   if(!g_wb5_rebuilding)
   {
      WB5_Log("STRONG_RANGE_5S",d,g_wb5_ranges[p].time_msc,"W2>W3>HW>SW",0,g_wb5_ranges[p].time_msc);
      WB5_EmitTriggerForRange(g_wb5_ranges[p]);
   }
   WB5_ResetCycle(c,d);
}

// Historical rebuilds discover future Strong Ranges before the M1 replay has
// reached them.  Publish only the ranges whose real completion time is at or
// before the current chronological boundary; this lets a later Restart cancel
// permission before any future range is emitted.
inline void WB5_PublishUntil(const long until_msc)
{
   if(until_msc<=0) return;
   for(int i=0;i<g_wb5_range_count;i++)
      if(!g_wb5_ranges[i].emitted && g_wb5_ranges[i].time_msc<=until_msc)
         WB5_EmitTriggerForRange(g_wb5_ranges[i]);
}

inline void WB5_PublishHistoricalEvents()
{
   for(int i=1;i<g_wb5_range_count;i++)
   {
      WB5RangeEvent key=g_wb5_ranges[i];
      int j=i-1;
      while(j>=0 && g_wb5_ranges[j].time_msc>key.time_msc)
      { g_wb5_ranges[j+1]=g_wb5_ranges[j]; j--; }
      g_wb5_ranges[j+1]=key;
   }
   for(int i=0;i<g_wb5_range_count;i++)
   {
      WB5RangeEvent e=g_wb5_ranges[i];
      WB5_Log("STRONG_RANGE_5S",e.direction,e.time_msc,"W2>W3>HW>SW",0,e.time_msc);
   }
   for(int i=0;i<g_wb5_mtc_count;i++)
      WB5_Log("MTC_5S",g_wb5_mtc_events[i].direction,g_wb5_mtc_events[i].time_msc,"second_opposite_W3",0,0);
}

inline void WB5_AnalyzeDirection(WB5Cycle &c,const Direction d)
{
   const int n=g_wb5_bar_count; if(n<4) return;
   int search_floor=0;
   // A failed downstream wave invalidates the active C1.  Without this
   // recovery the first historical candidate can remain active forever and
   // later real 5-second bars are never reconsidered.
   if(c.active && c.w3_c1<0)
   {
      search_floor=MathMax(0,c.w2_c1+1);
      WB5_ResetCycle(c,d);
   }
   else if(c.active && c.w3_c1>=0 && c.hw_index<0 && n-c.w3_end>InpMaxBarsInWave)
   {
      search_floor=MathMax(0,c.w2_c1+1);
      WB5_ResetCycle(c,d);
   }
   else if(c.active && c.hw_index>=0 && c.sw_index<0 && n-c.hw_index>InpMaxBarsInWave)
   {
      search_floor=MathMax(0,c.w2_c1+1);
      WB5_ResetCycle(c,d);
   }
   if(!c.active)
   {
      int first=MathMax(search_floor,n-2*InpMaxBarsInWave-4),best=-1,best_end=-1;
      for(int i=first;i<n-1;i++){int e=-1;bool ok=(d==DIR_UP?WB5_FindW2Up(i,n,e):WB5_FindW2Down(i,n,e));if(ok&&e>best_end){best=i;best_end=e;}}
      if(best<0) return; c.active=true;c.direction=d;c.w2_c1=best;c.w2_end=best_end;
   }
   if(c.w3_c1<0){int from=c.w2_end;if(from>=0&&from<n-1){int w=WB5_ExtremeIndex(from,n-1,d),e=-1;if((d==DIR_UP?WB5_FindW3Up(w,n,e):WB5_FindW3Down(w,n,e))&&e<n){c.w3_c1=w;c.w3_end=e;}}}
   if(c.w3_c1<0||c.w3_end<0) return;
   if(!c.w3_mtc_counted)
   {
      c.w3_mtc_counted=true;
      WB5_RecordMtcFromW3(d,g_wb5_bars[c.w3_end].last_tick_msc);
   }
   if(c.hw_index<0) for(int i=c.w3_end+1;i<n;i++) if((d==DIR_UP&&g_wb5_bars[i].high>g_wb5_bars[c.w2_c1].high)||(d==DIR_DOWN&&g_wb5_bars[i].low<g_wb5_bars[c.w2_c1].low)){c.hw_index=i;c.hw_time_msc=g_wb5_bars[i].last_tick_msc;break;}
   if(c.hw_index<0) return;
   if(c.sw_index<0) for(int i=c.hw_index+1;i<n;i++) if((d==DIR_UP&&g_wb5_bars[i].high>g_wb5_bars[c.w3_c1].high)||(d==DIR_DOWN&&g_wb5_bars[i].low<g_wb5_bars[c.w3_c1].low)){c.sw_index=i;c.sw_time_msc=g_wb5_bars[i].last_tick_msc;break;}
   if(c.sw_index>=0) WB5_EmitStrongRange(d,c);
}
inline void WB5_Analyze(){WB5_AnalyzeDirection(g_wb5_up,DIR_UP);WB5_AnalyzeDirection(g_wb5_down,DIR_DOWN);}

inline void WB5_FinalizeBar()
{
   if(g_wb5_slot_msc<0||g_wb5_current.ticks<=0) return;
   if(g_wb5_bar_count>=WB5_MAX_BARS)
   {
      // All cycle indices refer to the retained bar array.  Once the oldest
      // bar is evicted, preserving those indices would point W2/W3/HW/SW at
      // unrelated candles.  Restart the bounded detector from the retained
      // window; already emitted ranges remain immutable in g_wb5_ranges.
      for(int i=1;i<g_wb5_bar_count;i++) g_wb5_bars[i-1]=g_wb5_bars[i];
      g_wb5_bar_count--;
      WB5_ResetCycle(g_wb5_up,DIR_UP);
      WB5_ResetCycle(g_wb5_down,DIR_DOWN);
   }
   WB5_AssignInsideFlag(g_wb5_current); ArrayResize(g_wb5_bars,g_wb5_bar_count+1);g_wb5_bars[g_wb5_bar_count]=g_wb5_current;g_wb5_bar_count++;WB5_Analyze();
}
inline void WB5_ProcessTick(const MqlTick &tick)
{
   long msc=tick.time_msc;if(msc<=0)msc=(long)tick.time*1000;if(msc<=0||msc<=g_wb5_last_tick_msc)return;long slot=(msc/WB5_SECONDS_MSC)*WB5_SECONDS_MSC;
   double px=(tick.last>0.0?tick.last:(tick.bid>0.0?tick.bid:tick.ask));if(px<=0.0)return;
   if(slot!=g_wb5_slot_msc){WB5_FinalizeBar();g_wb5_slot_msc=slot;g_wb5_current.slot_msc=slot;g_wb5_current.first_tick_msc=msc;g_wb5_current.last_tick_msc=msc;g_wb5_current.open=px;g_wb5_current.high=px;g_wb5_current.low=px;g_wb5_current.close=px;g_wb5_current.ticks=1;}
   else{g_wb5_current.high=MathMax(g_wb5_current.high,px);g_wb5_current.low=MathMin(g_wb5_current.low,px);g_wb5_current.close=px;g_wb5_current.last_tick_msc=msc;g_wb5_current.ticks++;}g_wb5_last_tick_msc=msc;
}
inline void WB5_ProcessRange(const string sym,const long from_msc,const long to_msc)
{
   if(!g_wb5_active||sym!=g_wb5_symbol||to_msc<from_msc)return;long cursor=from_msc;const long chunk=3600LL*1000LL;
   while(cursor<=to_msc){long end=to_msc;if(end>cursor+chunk-1)end=cursor+chunk-1;MqlTick ticks[];int n=CopyTicksRange(sym,ticks,COPY_TICKS_ALL,cursor,end);if(n>0)for(int i=0;i<n;i++)WB5_ProcessTick(ticks[i]);cursor=end+1;}WB5_Log("TICK_RANGE_PROCESSED",DIR_UP,to_msc,"CopyTicksRange");
}
inline void WB5_RebuildHistory(const string sym,const datetime from_time,const datetime to_time)
{
   WB5_Reset(sym); g_wb5_rebuilding=true;
   long f=(long)from_time*1000,t=(long)to_time*1000;
   if(f>0&&t>=f) WB5_ProcessRange(sym,f,t);
   WB5_FinalizeBar(); g_wb5_rebuilding=false; WB5_PublishHistoricalEvents();
   g_wb5_history_symbol=sym; g_wb5_history_from_msc=f; g_wb5_history_to_msc=t;
}
inline bool WB5_HistoryWindowMatches(const string sym,const datetime from_time,const datetime to_time)
{
   return g_wb5_history_symbol==sym && g_wb5_history_from_msc==(long)from_time*1000 && g_wb5_history_to_msc==(long)to_time*1000;
}
inline void WB5_LivePoll(){if(!g_wb5_active)return;long f=(g_wb5_last_tick_msc>0?g_wb5_last_tick_msc+1:(long)TimeCurrent()*1000-30000);WB5_ProcessRange(g_wb5_symbol,f,(long)TimeCurrent()*1000);}

inline long WB5_ResolveReadyMsc(const Direction d,const long bar_time_msc,const double edge)
{
   if(g_wb5_symbol==""||bar_time_msc<=0||edge<=0.0) return 0;
   MqlTick ticks[];
   const long end_msc=bar_time_msc+60000-1;
   const int n=CopyTicksRange(g_wb5_symbol,ticks,COPY_TICKS_ALL,bar_time_msc,end_msc);
   if(n<=0) return 0;
   for(int i=0;i<n;i++)
   {
      long m=ticks[i].time_msc;
      if(m<=0) m=(long)ticks[i].time*1000;
      double px=(ticks[i].last>0.0?ticks[i].last:(ticks[i].bid>0.0?ticks[i].bid:ticks[i].ask));
      if(m<=0||px<=0.0) continue;
      if((d==DIR_UP && px<=edge)||(d==DIR_DOWN && px>=edge)) return m;
   }
   return 0;
}
inline void WB5_SetReady(const Direction d,const string generation,const long ready_msc)
{
   g_wb5_ready=true;g_wb5_ready_direction=d;g_wb5_ready_msc=ready_msc;g_wb5_generation=generation;WB5_Log("TRIGGER_READY",d,ready_msc,"M1_C4",ready_msc);
   WB5_PublishUntil(ready_msc);
}
inline void WB5_CancelReady(const Direction d,const long restart_msc,const string reason)
{
   const bool was_active=(g_wb5_ready || g_wb5_generation!="");
   g_wb5_ready=false; g_wb5_restart_msc=restart_msc; g_wb5_ready_msc=0; g_wb5_generation="";
   if(was_active) WB5_Log(reason,d,restart_msc,"M1_COORDINATOR");
}
inline long WB5_ResolveRestartMsc(const long bar_time_msc)
{
   if(g_wb5_symbol==""||bar_time_msc<=0) return 0;
   MqlTick ticks[];
   const int n=CopyTicksRange(g_wb5_symbol,ticks,COPY_TICKS_ALL,bar_time_msc,bar_time_msc+60000-1);
   for(int i=0;i<n;i++)
   {
      long m=ticks[i].time_msc;
      if(m<=0) m=(long)ticks[i].time*1000;
      if(m>=bar_time_msc) return m;
   }
   return 0;
}
inline void WB5_CancelReadyAtBar(const Direction d,const long bar_time_msc,const string reason)
{
   long exact=WB5_ResolveRestartMsc(bar_time_msc);
   if(exact<=0)
   {
      WB5_Log("RESTART_TIME_UNAVAILABLE",d,bar_time_msc,"restart_tick_not_found");
      exact=bar_time_msc;
   }
   WB5_CancelReady(d,exact,reason);
}
inline void WB5_OnInstanceReady(const Direction d,const string generation,const long bar_time_msc,const double zone_edge){const long exact_msc=WB5_ResolveReadyMsc(d,bar_time_msc,zone_edge);if(exact_msc<=0){WB5_Log("READY_TIME_UNAVAILABLE",d,bar_time_msc,"C4_tick_not_found");return;}WB5_SetReady(d,generation,exact_msc);}

#endif
