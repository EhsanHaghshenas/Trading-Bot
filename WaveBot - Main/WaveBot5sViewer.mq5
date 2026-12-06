#property strict
#property version "1.00"
#property description "Visual review of WaveBot 5-second real-tick candle/wave archive"
#property description "Attach to the WB5_<symbol> custom M1 chart; x-axis uses synthetic M1 time."

// The producer runs in WaveBot on the ordinary M1 chart. This viewer is
// analytical only. The actual timestamp, wave ID and tick_msc are shown in
// each marker tooltip. This viewer NEVER sends trade/trigger commands.

input bool InpShowC1=true;
input bool InpShowW2=true;
input bool InpShowW3=true;
input bool InpShowHW=true;
input bool InpShowSR=true;
input bool InpShowMTC=true;
input bool InpShowTriggers=true;
input int InpMaxVisibleObjects=1200;

#define WB5VV_PREFIX "WB5VV_"
static datetime g_base_real=0;
static datetime g_base_virtual=0;
static string g_csv="";
static long g_previous_size=-1;
static int g_count=0;
static datetime g_event_synthetic[];
static datetime g_event_real[];
static string g_event_kind[];
static string g_event_dir[];
static int g_event_wave[];
static double g_event_price[];
static ulong g_event_msc[];
static datetime g_event_start_real[];
static double g_event_second_price[];
static long g_previous_first=-1;
static long g_previous_visible=-1;

string ViewerNameKey(string symbol)
{
   StringReplace(symbol,".","_");
   StringReplace(symbol,"/","_");
   StringReplace(symbol,"\\","_");
   StringReplace(symbol,":","_");
   return symbol;
}

bool ParseViewerName(string &source)
{
   const string prefix="WB5_";
   if(StringFind(_Symbol,prefix)!=0) return false;
   source=StringSubstr(_Symbol,StringLen(prefix));
   return StringLen(source)>0;
}

void ViewerClear()
{
   for(int i=ObjectsTotal(0,0,-1)-1;i>=0;i--)
   {
      const string name=ObjectName(0,i,0,-1);
      if(StringFind(name,WB5VV_PREFIX)==0) ObjectDelete(0,name);
   }
}

void ViewerAllocate(const int n)
{
   if(n<1) return;
   ArrayResize(g_event_synthetic,n,256);
   ArrayResize(g_event_real,n,256);
   ArrayResize(g_event_kind,n,256);
   ArrayResize(g_event_dir,n,256);
   ArrayResize(g_event_wave,n,256);
   ArrayResize(g_event_price,n,256);
   ArrayResize(g_event_msc,n,256);
   ArrayResize(g_event_start_real,n,256);
   ArrayResize(g_event_second_price,n,256);
}

string ViewerEventName(const int code)
{
   if(code==1) return "C1";
   if(code==2) return "W2";
   if(code==3) return "W3";
   if(code==4) return "HW";
   if(code==5) return "SR";
   if(code==6) return "MTC";
   if(code==7) return "T";
   if(code==8) return "W2S1";
   if(code==9) return "W2S2";
   if(code==10) return "W2S3";
   if(code==11) return "W3S1";
   if(code==12) return "W3S2";
   if(code==13) return "W3S3";
   if(code==14) return "W3C1";
   if(code==15) return "NSR";
   return "UNKNOWN";
}

bool ViewerReadFile()
{
   ResetLastError();
   const int h=FileOpen(g_csv,FILE_COMMON|FILE_BIN|FILE_READ|
                      FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h==INVALID_HANDLE) return false;
   const long size=(long)FileSize(h);
   if(size==g_previous_size)
   {
      FileClose(h);
      return false;
   }
   if(size<24)
   {
      FileClose(h);
      return false;
   }
   const int magic=FileReadInteger(h,INT_VALUE);
   const int version=FileReadInteger(h,INT_VALUE);
   const datetime real_start=(datetime)FileReadLong(h);
   const datetime virtual_start=(datetime)FileReadLong(h);
   if(magic!=0x57423556 || version!=2 || real_start<=0)
   {
      FileClose(h);
      Print("[WB5-VIEWER] Invalid binary archive header.");
      return false;
   }
   g_count=0;
   g_base_real=real_start;
   g_base_virtual=virtual_start;
   // Each v2 record is 52 bytes; ignore an in-flight partial record.
   while((long)FileTell(h)+52<=size)
   {
      const int code=FileReadInteger(h,INT_VALUE);
      const int direction=FileReadInteger(h,INT_VALUE);
      const int id=FileReadInteger(h,INT_VALUE);
      const datetime t=(datetime)FileReadLong(h);
      const double price=FileReadDouble(h);
      const ulong msc=(ulong)FileReadLong(h);
      const datetime zone_start=(datetime)FileReadLong(h);
      const double zone_other=FileReadDouble(h);
      if(code<1 || code>15 || t<g_base_real) continue;
      const datetime synthetic=(datetime)((long)g_base_virtual+
                                         ((long)(t-g_base_real)/5)*60);
      if(synthetic<=0) continue;
      const int ix=g_count++;
      ViewerAllocate(g_count);
      g_event_synthetic[ix]=synthetic;
      g_event_real[ix]=t;
      g_event_kind[ix]=ViewerEventName(code);
      g_event_dir[ix]=(direction==0?"UP":"DOWN");
      g_event_wave[ix]=id;
      g_event_price[ix]=price;
      g_event_msc[ix]=msc;
      g_event_start_real[ix]=zone_start;
      g_event_second_price[ix]=zone_other;
   }
   FileClose(h);
   g_previous_size=size;
   return true;
}

bool ViewerShowKind(const string kind)
{
   if(kind=="C1") return InpShowC1;
   if(kind=="W2" || StringFind(kind,"W2S")==0) return InpShowW2;
   if(kind=="W3" || StringFind(kind,"W3S")==0 || kind=="W3C1") return InpShowW3;
   if(kind=="HW") return InpShowHW;
   if(kind=="SR" || kind=="NSR") return InpShowSR;
   if(kind=="MTC") return InpShowMTC;
   if(kind=="T") return InpShowTriggers;
   return true;
}

color ViewerColor(const string kind,const string direction)
{
   if(kind=="T") return direction=="UP" ? clrLime : clrTomato;
   if(kind=="SR") return clrOrange;
   if(kind=="NSR") return clrLimeGreen;
   if(kind=="MTC") return clrMagenta;
   if(kind=="HW") return clrGold;
   if(kind=="W3" || StringFind(kind,"W3")==0) return clrDeepSkyBlue;
   if(kind=="W2" || StringFind(kind,"W2")==0) return clrAqua;
   return clrSilver;
}

void ViewerRender()
{
   long first=0,visible=0;
   if(!ChartGetInteger(0,CHART_FIRST_VISIBLE_BAR,0,first) ||
      !ChartGetInteger(0,CHART_VISIBLE_BARS,0,visible)) return;
   if(visible<1) return;
   const int firstIndex=(int)first;
   const int rightIndex=(int)MathMax(0,first-visible+1);
   const datetime leftTime=iTime(_Symbol,PERIOD_M1,firstIndex);
   const datetime rightTime=iTime(_Symbol,PERIOD_M1,rightIndex);
   if(leftTime==0 || rightTime==0) return;
   ViewerClear();
   int drawn=0;
   for(int i=g_count-1;i>=0 && drawn<InpMaxVisibleObjects;i--)
   {
      const datetime t=g_event_synthetic[i];
      if(t<leftTime || t>rightTime) continue;
      if(!ViewerShowKind(g_event_kind[i])) continue;
      const string name=WB5VV_PREFIX+IntegerToString(i);
      bool zone=(g_event_kind[i]=="SR" && g_event_start_real[i]>0 &&
                 g_event_second_price[i]>0.0 &&
                 g_event_start_real[i]<=g_event_real[i]);
      datetime begin=0;
      if(zone)
      {
         begin=(datetime)((long)g_base_virtual+
                  ((long)(g_event_start_real[i]-g_base_real)/5)*60);
         if(begin>=t) begin=t-60;
      }
      if(zone)
      {
         if(!ObjectCreate(0,name,OBJ_RECTANGLE,0,begin,g_event_price[i],
                          t,g_event_second_price[i])) continue;
         ObjectSetInteger(0,name,OBJPROP_FILL,false);
         ObjectSetInteger(0,name,OBJPROP_BACK,true);
      }
      else
      {
         if(!ObjectCreate(0,name,OBJ_TEXT,0,t,g_event_price[i])) continue;
         ObjectSetString(0,name,OBJPROP_TEXT,g_event_kind[i]);
         ObjectSetInteger(0,name,OBJPROP_FONTSIZE,8);
         ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_CENTER);
      }
      ObjectSetInteger(0,name,OBJPROP_COLOR,ViewerColor(g_event_kind[i],g_event_dir[i]));
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      const string tooltip=g_event_kind[i]+" "+g_event_dir[i]+
        " | Wave="+IntegerToString(g_event_wave[i])+
        " | REAL TIME="+TimeToString(g_event_real[i],TIME_DATE|TIME_SECONDS)+
        " | tick_msc="+IntegerToString((long)g_event_msc[i]);
      ObjectSetString(0,name,OBJPROP_TOOLTIP,tooltip);
      drawn++;
   }
   Comment("WaveBot real-tick 5-second candles | synthetic M1 time axis | ",
           "real timestamp in marker tooltip and custom real_volume\n",
           "Events=",g_count," | visible markers=",drawn,
           " | binary event archive=",g_csv);
   ChartRedraw(0);
   g_previous_first=first;
   g_previous_visible=visible;
}

int OnInit()
{
   if(_Period!=PERIOD_M1)
   {
      Print("[WB5-VIEWER] Attach on custom WB5_ symbol M1 chart.");
      return INIT_PARAMETERS_INCORRECT;
   }
   string source="";
   if(!ParseViewerName(source))
   {
      Print("[WB5-VIEWER] Symbol must begin with WB5_.");
      return INIT_PARAMETERS_INCORRECT;
   }
   g_csv="WB5_"+ViewerNameKey(source)+"_events.wb5";
   EventSetTimer(2);
   ViewerReadFile();
   ViewerRender();
   return INIT_SUCCEEDED;
}

void OnTick() {}

void OnTimer()
{
   const bool changed=ViewerReadFile();
   long first=0,visible=0;
   ChartGetInteger(0,CHART_FIRST_VISIBLE_BAR,0,first);
   ChartGetInteger(0,CHART_VISIBLE_BARS,0,visible);
   if(changed || first!=g_previous_first || visible!=g_previous_visible)
      ViewerRender();
}

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(id==CHARTEVENT_CHART_CHANGE) ViewerRender();
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ViewerClear();
   Comment("");
}
