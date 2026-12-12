//+------------------------------------------------------------------+
//|                                                    ExportATR.mq5 |
//|   Export N closed bars: Wilder ATR (self) vs built-in iATR       |
//|   No account number, server name, or broker name is exported.    |
//+------------------------------------------------------------------+
#property copyright "mql5-python-parity-harness"
#property version   "1.00"
#property script_show_inputs

#include <WilderATR.mqh>

input int    InpBars      = 5000;            // Number of closed bars (oldest -> newest)
input int    InpAtrPeriod = 14;              // ATR period
input string InpOutFile   = "atr_parity.csv";// Output CSV in Common\Files

void OnStart()
{
   if(InpBars < InpAtrPeriod + 50 || InpAtrPeriod < 1)
   {
      Print("ERROR: Invalid InpBars or InpAtrPeriod.");
      return;
   }

   MqlRates rates[];
   ArraySetAsSeries(rates, false); // Oldest -> newest
   int copied = CopyRates(_Symbol, _Period, 1, InpBars, rates);
   if(copied < InpAtrPeriod + 50)
   {
      PrintFormat("ERROR: CopyRates returned %d/%d bars.", copied, InpBars);
      return;
   }

   double h[], l[], c[], atr_wilder[];
   ArrayResize(h, copied);
   ArrayResize(l, copied);
   ArrayResize(c, copied);
   for(int i = 0; i < copied; i++)
   {
      h[i] = rates[i].high;
      l[i] = rates[i].low;
      c[i] = rates[i].close;
   }

   if(!CalcWilderATR(h, l, c, copied, InpAtrPeriod, atr_wilder))
   {
      Print("ERROR: CalcWilderATR failed.");
      return;
   }

   int handle_iatr = iATR(_Symbol, _Period, InpAtrPeriod);
   if(handle_iatr == INVALID_HANDLE)
   {
      PrintFormat("ERROR: Failed to create iATR handle (err=%d).", GetLastError());
      return;
   }

   double atr_builtin[];
   ArraySetAsSeries(atr_builtin, false); // Oldest -> newest
   int copied_buf = CopyBuffer(handle_iatr, 0, 1, copied, atr_builtin);
   IndicatorRelease(handle_iatr);

   if(copied_buf != copied)
   {
      PrintFormat("ERROR: CopyBuffer iATR returned %d/%d values.", copied_buf, copied);
      return;
   }

   int fh = FileOpen(InpOutFile, FILE_WRITE | FILE_CSV | FILE_COMMON | FILE_ANSI, ',');
   if(fh == INVALID_HANDLE)
   {
      PrintFormat("ERROR: Failed to open %s (err=%d).", InpOutFile, GetLastError());
      return;
   }

   int mt5_build = (int)TerminalInfoInteger(TERMINAL_BUILD);
   // Non-sensitive metadata header (no account number, server name, or broker name)
   FileWrite(fh, StringFormat("# meta: symbol=%s|timeframe=%s|bars=%d|period=%d|mt5_build=%d",
                              _Symbol, EnumToString(_Period), copied, InpAtrPeriod, mt5_build));

   FileWrite(fh, "time", "open", "high", "low", "close", "atr_wilder_mql5", "atr_ima_builtin");
   for(int i = 0; i < copied; i++)
   {
      string t_str = TimeToString(rates[i].time, TIME_DATE | TIME_MINUTES);
      double w_val = (atr_wilder[i] == EMPTY_VALUE || !MathIsValidNumber(atr_wilder[i])) ? 0.0 : atr_wilder[i];
      double b_val = (atr_builtin[i] == EMPTY_VALUE || !MathIsValidNumber(atr_builtin[i])) ? 0.0 : atr_builtin[i];

      FileWrite(fh,
                t_str,
                DoubleToString(rates[i].open,  10),
                DoubleToString(rates[i].high,  10),
                DoubleToString(rates[i].low,   10),
                DoubleToString(rates[i].close, 10),
                DoubleToString(w_val, 10),
                DoubleToString(b_val, 10));
   }
   FileClose(fh);

   PrintFormat("DONE ExportATR | Symbol=%s | TF=%s | Bars=%d | MT5 Build=%d | File=Common\\Files\\%s",
               _Symbol, EnumToString(_Period), copied, mt5_build, InpOutFile);
}
//+------------------------------------------------------------------+