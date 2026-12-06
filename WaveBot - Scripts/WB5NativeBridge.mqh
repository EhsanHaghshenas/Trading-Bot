#ifndef WAVEBOT_WB5_NATIVE_BRIDGE_MQH
#define WAVEBOT_WB5_NATIVE_BRIDGE_MQH

// This file is an ANALYTICAL SR source adapter, not a wave algorithm.
// Native WaveBot running on the synthetic WB5_* chart invokes the unchanged
// StrongRange.mqh predicates and publishes only their confirmed SR events.
// Real M1 WaveBot may then validate the exact first crossing tick in the
// associated REAL five-second bucket and apply its Coordinator permission.

#define WB5N_MAGIC 0x5742354e
#define WB5N_VERSION 1
#define WB5N_EVENT_BYTES 24

static int      g_wb5n_handle=INVALID_HANDLE;
static datetime g_wb5n_real_from=0;
static datetime g_wb5n_virtual_from=0;
static int      g_wb5n_written=0;
static int      g_wb5n_error_count=0;
static uint     g_wb5n_hash=216613626;
static string   g_wb5n_source_symbol="";

inline string WB5N_SignalFile(const string source)
{
   string name=source;
   StringReplace(name,".","_");
   StringReplace(name,"/","_");
   StringReplace(name,"\\","_");
   StringReplace(name,":","_");
   return "WB5_"+name+"_native_sr.wb5";
}

inline bool WB5N_BeginNativeChart()
{
   if(!InpS5ChartAnalysisMode) return false;
   if(g_wb5n_handle!=INVALID_HANDLE)
   {
      FileClose(g_wb5n_handle);
      g_wb5n_handle=INVALID_HANDLE;
   }
   const string file=_Symbol+"_events.wb5";
   const int meta=FileOpen(file,FILE_COMMON|FILE_BIN|FILE_READ|
                           FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(meta==INVALID_HANDLE)
   {
      Print("[WB5-NATIVE] Cannot read real-to-virtual time mapping: ",file);
      return false;
   }
   int magic=FileReadInteger(meta,INT_VALUE);
   int version=FileReadInteger(meta,INT_VALUE);
   g_wb5n_real_from=(datetime)FileReadLong(meta);
   g_wb5n_virtual_from=(datetime)FileReadLong(meta);
   FileClose(meta);
   if(magic!=0x57423556 || version!=2 ||
      g_wb5n_real_from<=0 || g_wb5n_virtual_from<=0)
   {
      Print("[WB5-NATIVE] Invalid event archive mapping. The producer must run first.");
      return false;
   }
   // Every WB5 chart name starts with WB5_. The original (sanitized) symbol
   // remains the suffix. All three chart roles must use the same MT5 terminal.
   g_wb5n_source_symbol=StringSubstr(_Symbol,4);
   const string output=WB5N_SignalFile(g_wb5n_source_symbol);
   ResetLastError();
   g_wb5n_handle=FileOpen(output,FILE_COMMON|FILE_BIN|FILE_WRITE|FILE_SHARE_READ);
   if(g_wb5n_handle==INVALID_HANDLE)
   {
      Print("[WB5-NATIVE] Cannot publish SR signals: ",output,
            " error=",GetLastError());
      return false;
   }
   g_wb5n_written=0;
   g_wb5n_error_count=0;
   g_wb5n_hash=216613626;
   FileWriteInteger(g_wb5n_handle,WB5N_MAGIC,INT_VALUE);
   FileWriteInteger(g_wb5n_handle,WB5N_VERSION,INT_VALUE);
   FileWriteLong(g_wb5n_handle,(long)g_wb5n_real_from);
   FileWriteLong(g_wb5n_handle,(long)g_wb5n_virtual_from);
   FileWriteInteger(g_wb5n_handle,0,INT_VALUE); // 0 = NOT COMMITTED
   FileWriteInteger(g_wb5n_handle,0,INT_VALUE); // committed event count
   FileWriteInteger(g_wb5n_handle,0,INT_VALUE); // integrity fingerprint
   return true;
}

inline void WB5N_OnNativeSR(const Direction dir,const datetime virtual_time,
                             const double breakout_reference,
                             const int native_wave_id)
{
   if(!InpS5ChartAnalysisMode || g_wb5n_handle==INVALID_HANDLE ||
      virtual_time<g_wb5n_virtual_from || breakout_reference<=0.0) return;
   uint written=0;
   written+=FileWriteInteger(g_wb5n_handle,(int)dir,INT_VALUE);
   written+=FileWriteLong(g_wb5n_handle,(long)virtual_time);
   written+=FileWriteDouble(g_wb5n_handle,breakout_reference);
   written+=FileWriteInteger(g_wb5n_handle,native_wave_id,INT_VALUE);
   if(written==WB5N_EVENT_BYTES)
   {
      g_wb5n_written++;
      const uint value=(uint)((long)virtual_time ^
                         (long)MathRound(breakout_reference*100000.0) ^
                         (int)dir ^ native_wave_id);
      g_wb5n_hash=(g_wb5n_hash*33)^value;
   }
   else g_wb5n_error_count++;
}

inline void WB5N_CommitNativeChart()
{
   if(g_wb5n_handle==INVALID_HANDLE) return;
   const bool valid=(g_wb5n_error_count==0);
   FileSeek(g_wb5n_handle,24,SEEK_SET);
   FileWriteInteger(g_wb5n_handle,(valid?1:0),INT_VALUE);
   FileWriteInteger(g_wb5n_handle,g_wb5n_written,INT_VALUE);
   FileWriteInteger(g_wb5n_handle,(int)g_wb5n_hash,INT_VALUE);
   FileFlush(g_wb5n_handle);
   FileClose(g_wb5n_handle);
   g_wb5n_handle=INVALID_HANDLE;
   Print("[WB5-NATIVE] ",(valid?"COMMITTED":"INVALID"),
         " SR events=",g_wb5n_written,
         " write_errors=",g_wb5n_error_count);
}

inline void WB5N_Close()
{
   if(g_wb5n_handle==INVALID_HANDLE) return;
   FileClose(g_wb5n_handle);
   g_wb5n_handle=INVALID_HANDLE;
}

#endif // WAVEBOT_WB5_NATIVE_BRIDGE_MQH
