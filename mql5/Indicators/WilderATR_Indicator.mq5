#property copyright "mql5-python-parity-harness"
#property version   "1.00"
#property indicator_separate_window
#property indicator_buffers 1
#property indicator_plots   1

#property indicator_label1  "WilderATR"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

#include <WilderATR.mqh>

input int InpPeriod = 14; // Wilder ATR Period

double ExtAtrBuffer[];

int OnInit()
{
   if(InpPeriod < 1)
      return(INIT_PARAMETERS_INCORRECT);

   SetIndexBuffer(0, ExtAtrBuffer, INDICATOR_DATA);
   ArraySetAsSeries(ExtAtrBuffer, false);
   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, InpPeriod - 1);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, StringFormat("WilderATR(%d)", InpPeriod));
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits + 2);
   return(INIT_SUCCEEDED);
}

int OnCalculate(
   const int rates_total,
   const int prev_calculated,
   const datetime &time[],
   const double &open[],
   const double &high[],
   const double &low[],
   const double &close[],
   const long &tick_volume[],
   const long &volume[],
   const int &spread[]
)
{
   if(rates_total < InpPeriod)
      return(0);

   // Ensure chronological indexing (0 = oldest, rates_total - 1 = newest)
   bool h_series = ArrayGetAsSeries(high);
   bool l_series = ArrayGetAsSeries(low);
   bool c_series = ArrayGetAsSeries(close);

   if(!h_series && !l_series && !c_series)
   {
      if(!CalcWilderATR(high, low, close, rates_total, InpPeriod, ExtAtrBuffer))
         return(0);
   }
   else
   {
      double h_copy[], l_copy[], c_copy[];
      ArrayResize(h_copy, rates_total);
      ArrayResize(l_copy, rates_total);
      ArrayResize(c_copy, rates_total);
      for(int i = 0; i < rates_total; i++)
      {
         int src = rates_total - 1 - i;
         h_copy[i] = h_series ? high[src] : high[i];
         l_copy[i] = l_series ? low[src]  : low[i];
         c_copy[i] = c_series ? close[src]: close[i];
      }
      if(!CalcWilderATR(h_copy, l_copy, c_copy, rates_total, InpPeriod, ExtAtrBuffer))
         return(0);
   }

   return(rates_total);
}
//+------------------------------------------------------------------+