#property copyright "mql5-python-parity-harness"
#property version   "1.01"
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

   if(ind_copied != copied)
   {
      IndicatorRelease(handle);
      PrintFormat("ERROR: CopyBuffer returned %d != %d.", ind_copied, copied);
      return;
   }

   double max_diff = 0.0;
   double sum_diff = 0.0;
   int max_diff_idx = -1;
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
      {
         max_diff = d;
         max_diff_idx = i;
      }
      sum_diff += d;
      if(d > InpTol)
         exceed++;
      eval_cnt++;
   }

   double last_bar_diff = MathAbs(ind_buf[copied - 1] - atr_ref[copied - 1]);
   double mean_diff = (eval_cnt > 0) ? (sum_diff / (double)eval_cnt) : 0.0;
   bool pass = (eval_cnt >= 4000 && max_diff <= InpTol && exceed == 0);

   // Diagnostic secondary check: same seed using full chart history seen by indicator
   int chart_bars = Bars(_Symbol, _Period);
   int full_avail = chart_bars - 1;
   double full_max_diff = -1.0;
   if(full_avail >= copied)
   {
      MqlRates all_rates[];
      ArraySetAsSeries(all_rates, false);
      int got_all = CopyRates(_Symbol, _Period, 1, full_avail, all_rates);
      if(got_all >= copied)
      {
         double ha[], la[], ca[], atr_full[];
         ArrayResize(ha, got_all);
         ArrayResize(la, got_all);
         ArrayResize(ca, got_all);
         for(int i = 0; i < got_all; i++)
         {
            ha[i] = all_rates[i].high;
            la[i] = all_rates[i].low;
            ca[i] = all_rates[i].close;
         }
         if(CalcWilderATR(ha, la, ca, got_all, InpAtrPeriod, atr_full))
         {
            full_max_diff = 0.0;
            int offset = got_all - copied;
            for(int i = InpBurnIn; i < copied; i++)
            {
               double fd = MathAbs(ind_buf[i] - atr_full[offset + i]);
               if(fd > full_max_diff)
                  full_max_diff = fd;
            }
         }
      }
   }
   IndicatorRelease(handle);

   PrintFormat(
      "DONE VerifyATRIndicator | Symbol=%s | TF=%s | TotalBars=%d | BurnIn=%d | Evaluated=%d | MT5 Build=%d | max_abs_diff=%.12f (at_idx=%d) | last_bar_diff=%.12f | mean_abs_diff=%.12f | exceed=%d | ChartBars=%d | SameSeed_max_diff=%.15f | RESULT=%s",
      _Symbol, EnumToString(_Period), copied, InpBurnIn, eval_cnt,
      (int)TerminalInfoInteger(TERMINAL_BUILD),
      max_diff, max_diff_idx, last_bar_diff, mean_diff, exceed,
      chart_bars, full_max_diff, (pass ? "PASS" : "FAIL")
   );
}
//+------------------------------------------------------------------+