#property copyright "mql5-python-parity-harness"
#property version   "1.00"
#property script_show_inputs

#include <RiskLots.mqh>

input string InpOutFile = "lot_cases.csv";

struct LotCaseSpec
{
   string symbol;
   double balance;
   double risk_pct;
   double sl_distance;
   double tick_size;
   double tick_value_loss;
   double vol_min;
   double vol_max;
   double vol_step;
};

void AppendSymbolCases(
   LotCaseSpec &cases[],
   int &count,
   const string sym,
   const double tick_size,
   const double tick_value_loss,
   const double vol_min,
   const double vol_max,
   const double vol_step,
   const double sl_small,
   const double sl_mid,
   const double sl_wide
)
{
   double balances[4] = {150.0, 1000.0, 10000.0, 2500000.0};
   double risks[3]    = {0.25, 0.5, 1.5};
   double sls[3]      = {sl_small, sl_mid, sl_wide};

   // 12 representative & boundary cases per symbol
   for(int b = 0; b < 4; b++)
   {
      for(int r = 0; r < 3; r++)
      {
         int s_idx = (b + r) % 3;
         ArrayResize(cases, count + 1);
         cases[count].symbol          = sym;
         cases[count].balance         = balances[b];
         cases[count].risk_pct        = risks[r];
         cases[count].sl_distance     = sls[s_idx];
         cases[count].tick_size       = tick_size;
         cases[count].tick_value_loss = tick_value_loss;
         cases[count].vol_min         = vol_min;
         cases[count].vol_max         = vol_max;
         cases[count].vol_step        = vol_step;
         count++;
      }
   }
}

bool TryGetSymbolSpecs(
   const string sym,
   double &tick_size,
   double &tick_value_loss,
   double &vol_min,
   double &vol_max,
   double &vol_step
)
{
   if(!SymbolSelect(sym, true))
      return false;

   tick_size = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   tick_value_loss = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tick_value_loss <= 0.0)
      tick_value_loss = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   vol_min  = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   vol_max  = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
   vol_step = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);

   return (tick_size > 0.0 && tick_value_loss > 0.0 && vol_min > 0.0 && vol_max >= vol_min && vol_step > 0.0);
}

void OnStart()
{
   LotCaseSpec cases[];
   int count = 0;

   double ts, tv, vmin, vmax, vstep;

   // Symbol 1: XAUUSD (or fallback to current chart symbol)
   string s1 = "XAUUSD";
   if(!TryGetSymbolSpecs(s1, ts, tv, vmin, vmax, vstep))
   {
      s1 = _Symbol;
      if(!TryGetSymbolSpecs(s1, ts, tv, vmin, vmax, vstep))
      {
         ts = 0.01; tv = 1.0; vmin = 0.01; vmax = 100.0; vstep = 0.01;
      }
   }
   AppendSymbolCases(cases, count, s1, ts, tv, vmin, vmax, vstep, 5.0, 20.0, 60.0);

   // Symbol 2: EURUSD (or synthetic fallback if absent in MarketWatch)
   string s2 = "EURUSD";
   if(!TryGetSymbolSpecs(s2, ts, tv, vmin, vmax, vstep))
   {
      ts = 0.00001; tv = 1.0; vmin = 0.01; vmax = 100.0; vstep = 0.01;
   }
   AppendSymbolCases(cases, count, s2, ts, tv, vmin, vmax, vstep, 0.0010, 0.0035, 0.0120);

   // Symbol 3: USDJPY (or synthetic fallback if absent in MarketWatch)
   string s3 = "USDJPY";
   if(!TryGetSymbolSpecs(s3, ts, tv, vmin, vmax, vstep))
   {
      ts = 0.001; tv = 0.65; vmin = 0.01; vmax = 100.0; vstep = 0.01;
   }
   AppendSymbolCases(cases, count, s3, ts, tv, vmin, vmax, vstep, 0.15, 0.60, 2.00);

   int fh = FileOpen(InpOutFile, FILE_WRITE | FILE_CSV | FILE_COMMON | FILE_ANSI, ',');
   if(fh == INVALID_HANDLE)
   {
      PrintFormat("ERROR: FileOpen failed (%d)", GetLastError());
      return;
   }

   int mt5_build = (int)TerminalInfoInteger(TERMINAL_BUILD);
   // Strictly no account number, server name, or broker name
   FileWrite(fh, StringFormat("# meta: cases=%d|mt5_build=%d", count, mt5_build));

   FileWrite(
      fh,
      "case_id", "symbol", "balance", "risk_pct", "sl_distance",
      "tick_size", "tick_value_loss", "vol_min", "vol_max", "vol_step",
      "accepted_mql5", "volume_mql5", "reason_mql5"
   );

   for(int i = 0; i < count; i++)
   {
      double lots = 0.0;
      string reason = "";
      bool ok = CalcRiskLots(
         cases[i].balance,
         cases[i].risk_pct,
         cases[i].sl_distance,
         cases[i].tick_size,
         cases[i].tick_value_loss,
         cases[i].vol_min,
         cases[i].vol_max,
         cases[i].vol_step,
         lots,
         reason
      );

      FileWrite(
         fh,
         i + 1,
         cases[i].symbol,
         DoubleToString(cases[i].balance, 2),
         DoubleToString(cases[i].risk_pct, 4),
         DoubleToString(cases[i].sl_distance, 6),
         DoubleToString(cases[i].tick_size, 8),
         DoubleToString(cases[i].tick_value_loss, 8),
         DoubleToString(cases[i].vol_min, 4),
         DoubleToString(cases[i].vol_max, 4),
         DoubleToString(cases[i].vol_step, 4),
         ok ? 1 : 0,
         DoubleToString(lots, 4),
         reason
      );
   }

   FileClose(fh);
   PrintFormat("DONE ExportLotCases | Cases=%d | MT5 Build=%d | File=Common\\Files\\%s",
               count, mt5_build, InpOutFile);
}
//+------------------------------------------------------------------+