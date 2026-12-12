//+------------------------------------------------------------------+
//|                                                    WilderATR.mqh |
//|     Wilder ATR (matches ta==0.11.0 AverageTrueRange definition)  |
//+------------------------------------------------------------------+
#ifndef __WILDER_ATR_MQH__
#define __WILDER_ATR_MQH__

// Definition (identical to python/reference_atr.py & ta.volatility.AverageTrueRange):
// 1. TR[0] = high[0] - low[0]
// 2. TR[i] = max(high[i]-low[i], |high[i]-close[i-1]|, |low[i]-close[i-1]|) for i >= 1
// 3. Seed: ATR[period-1] = arithmetic mean of TR[0 .. period-1]
// 4. Wilder smoothing: ATR[i] = (ATR[i-1] * (period - 1) + TR[i]) / period for i >= period
// Note: input arrays high/low/close MUST be ordered oldest -> newest (non-series).
bool CalcWilderATR(const double &high[],
                   const double &low[],
                   const double &close[],
                   int n,
                   int period,
                   double &atr_out[])
{
   if(period < 1 || n < period)
      return false;

   double tr[];
   ArrayResize(tr, n);
   ArrayResize(atr_out, n);
   ArrayInitialize(atr_out, EMPTY_VALUE);

   tr[0] = high[0] - low[0];
   for(int i = 1; i < n; i++)
   {
      double hl = high[i] - low[i];
      double hc = MathAbs(high[i] - close[i - 1]);
      double lc = MathAbs(low[i] - close[i - 1]);
      tr[i] = MathMax(hl, MathMax(hc, lc));
   }

   double seed_sum = 0.0;
   for(int i = 0; i < period; i++)
      seed_sum += tr[i];

   atr_out[period - 1] = seed_sum / (double)period;
   for(int i = period; i < n; i++)
      atr_out[i] = (atr_out[i - 1] * (double)(period - 1) + tr[i]) / (double)period;

   return true;
}

#endif
