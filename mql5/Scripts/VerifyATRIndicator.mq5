#property copyright "mql5-python-parity-harness"
#property version   "1.00"
#property script_show_inputs

#include <WilderATR.mqh>

input int    InpAtrPeriod = 14;
input int    InpBars      = 5000;
input int    InpBurnIn    = 300;
input double InpTol       = 1e-8;

void OnStart()
{
   MqlRates rates[];
   ArraySetAsSeries(rates, false); // chronological: 0 = oldest
   int copied = CopyRates(_Symbol, _Period, 1, InpBars, rates);
   if(copied <= InpBurnIn + 100)
   {
      PrintFormat("ERROR: Insufficient bars copied (%d).", copied);
      return;
   }

   double h[], l[], c[], atr_ref[];
   ArrayResize(h, copied);
   ArrayResize(l, copied);
   ArrayResize(c, copied);
   for(int i = 0; i < copied; i++)
   {
      h[i] = rates[i].high;
      l[i] = rates[i].low;
      c[i] = rates[i].close;
   }

   if(!CalcWilderATR(h, l, c, copied, InpAtrPeriod, atr_ref))
   {
      Print("ERROR: CalcWilderATR failed.");
      return;
   }

   int handle = iCustom(_Symbol, _Period, "WilderATR_Indicator", InpAtrPeriod);
   if(handle == INVALID_HANDLE)
   {
      PrintFormat("ERROR: iCustom(WilderATR_Indicator) failed (%d). Ensure it is compiled in MQL5/Indicators/.", GetLastError());
      return;
   }

   for(int wait = 0; wait < 20 && BarsCalculated(handle) < copied; wait++)
      Sleep(50);

   double ind_buf[];
   ArraySetAsSeries(ind_buf, false);
   int ind_copied = CopyBuffer(handle, 0, 1, copied, ind_buf);
   IndicatorRelease(handle);

   if(ind_copied != copied)
   {
      PrintFormat("ERROR: CopyBuffer returned %d != %d.", ind_copied, copied);
      return;
   }

   double max_diff = 0.0;
   double sum_diff = 0.0;
   int exceed = 0;
   int eval_cnt = 0;

   for(int i = InpBurnIn; i < copied; i++)
   {
      if(ind_buf[i] == EMPTY_VALUE || atr_ref[i] == EMPTY_VALUE)
      {
         exceed++;
         continue;
      }
      double d = MathAbs(ind_buf[i] - atr_ref[i]);
      if(d > max_diff)
         max_diff = d;
      sum_diff += d;
      if(d > InpTol)
         exceed++;
      eval_cnt++;
   }

   double mean_diff = (eval_cnt > 0) ? (sum_diff / (double)eval_cnt) : 0.0;
   bool pass = (eval_cnt >= 4000 && max_diff <= InpTol && exceed == 0);

   PrintFormat(
      "DONE VerifyATRIndicator | Symbol=%s | TF=%s | TotalBars=%d | BurnIn=%d | Evaluated=%d | MT5 Build=%d | max_abs_diff=%.12f | mean_abs_diff=%.12f | exceed=%d | RESULT=%s",
      _Symbol, EnumToString(_Period), copied, InpBurnIn, eval_cnt,
      (int)TerminalInfoInteger(TERMINAL_BUILD),
      max_diff, mean_diff, exceed, (pass ? "PASS" : "FAIL")
   );
}
//+------------------------------------------------------------------+