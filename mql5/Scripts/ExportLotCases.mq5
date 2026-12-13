#property copyright "mql5-python-parity-harness"
#property version   "1.01"
#property script_show_inputs

#include <RiskLots.mqh>

input string InpOutFile = "lot_cases.csv";

struct LotCaseSpec
{
   string symbol;
   string spec_source;
   double balance;
   double risk_pct;
   double sl_distance;
   double tick_size;
   double tick_value_loss;
   double vol_min;
   double vol_max;
   double vol_step;
};

double RoundToCsvPrecision(const double val, const int digits)
{
   return StringToDouble(DoubleToString(val, digits));
}

void AddCase(
   LotCaseSpec &cases[],
   int &count,
   const string sym,
   const string spec_source,
   const double balance,
   const double risk_pct,
   const double sl_distance,
   const double tick_size,
   const double tick_value_loss,
   const double vol_min,
   const double vol_max,
   const double vol_step
)
{
   ArrayResize(cases, count + 1);
   cases[count].symbol          = sym;
   cases[count].spec_source     = spec_source;
   // Quantize inputs to exact CSV precision before MQL5 computation
   cases[count].balance         = RoundToCsvPrecision(balance, 2);
   cases[count].risk_pct        = RoundToCsvPrecision(risk_pct, 4);
   cases[count].sl_distance     = RoundToCsvPrecision(sl_distance, 6);
   cases[count].tick_size       = RoundToCsvPrecision(tick_size, 8);
   cases[count].tick_value_loss = RoundToCsvPrecision(tick_value_loss, 8);
   cases[count].vol_min         = RoundToCsvPrecision(vol_min, 4);
   cases[count].vol_max         = RoundToCsvPrecision(vol_max, 4);
   cases[count].vol_step        = RoundToCsvPrecision(vol_step, 4);
   count++;
}

void AppendSymbolCases(
   LotCaseSpec &cases[],
   int &count,
   const string sym,
   const string spec_source,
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

   for(int b = 0; b < 4; b++)
   {
      for(int r = 0; r < 3; r++)
      {
         int s_idx = (b + r) % 3;
         AddCase(
            cases, count, sym, spec_source,
            balances[b], risks[r], sls[s_idx],
            tick_size, tick_value_loss, vol_min, vol_max, vol_step
         );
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

   string s1 = "XAUUSD";
   string src1 = TryGetSymbolSpecs(s1, ts, tv, vmin, vmax, vstep) ? "LIVE" : "SYNTH";
   if(src1 == "SYNTH")
   {
      s1 = _Symbol;
      src1 = TryGetSymbolSpecs(s1, ts, tv, vmin, vmax, vstep) ? "LIVE" : "SYNTH";
      if(src1 == "SYNTH")
      { ts = 0.01; tv = 1.0; vmin = 0.01; vmax = 100.0; vstep = 0.01; }
   }
   AppendSymbolCases(cases, count, s1, src1, ts, tv, vmin, vmax, vstep, 5.0, 20.0, 60.0);

   string s2 = "EURUSD";
   string src2 = TryGetSymbolSpecs(s2, ts, tv, vmin, vmax, vstep) ? "LIVE" : "SYNTH";
   if(src2 == "SYNTH")
   { ts = 0.00001; tv = 1.0; vmin = 0.01; vmax = 100.0; vstep = 0.01; }
   AppendSymbolCases(cases, count, s2, src2, ts, tv, vmin, vmax, vstep, 0.0010, 0.0035, 0.0120);

   string s3 = "USDJPY";
   string src3 = TryGetSymbolSpecs(s3, ts, tv, vmin, vmax, vstep) ? "LIVE" : "SYNTH";
   if(src3 == "SYNTH")
   { ts = 0.001; tv = 0.65; vmin = 0.01; vmax = 100.0; vstep = 0.01; }
   AppendSymbolCases(cases, count, s3, src3, ts, tv, vmin, vmax, vstep, 0.15, 0.60, 2.00);

   // Synthetic boundary & epsilon-region block (fixed specs: 0.01 / 1.0 / [0.01, 100.0] / 0.01)
   AddCase(cases, count, "SYNTH_BOUNDARY", "SYNTH", 5000000.0, 2.0, 5.00, 0.01, 1.0, 0.01, 100.0, 0.01); // CLAMPED_MAX (raw=200)
   AddCase(cases, count, "SYNTH_BOUNDARY", "SYNTH",  100000.0, 1.0, 0.10, 0.01, 1.0, 0.01, 100.0, 0.01); // exact vol_max -> OK
   AddCase(cases, count, "SYNTH_BOUNDARY", "SYNTH",    1000.0, 1.0, 10.0, 0.01, 1.0, 0.01, 100.0, 0.01); // exact vol_min -> OK
   AddCase(cases, count, "SYNTH_BOUNDARY", "SYNTH",     990.0, 1.0, 10.0, 0.01, 1.0, 0.01, 100.0, 0.01); // just below vol_min -> SKIP_LOT_BELOW_MIN
   AddCase(cases, count, "SYNTH_EPSILON",  "SYNTH",    2900.0, 1.0, 1.00, 0.01, 1.0, 0.01, 100.0, 0.01); // raw=0.29 -> OK
   AddCase(cases, count, "SYNTH_EPSILON",  "SYNTH",    5700.0, 1.0, 1.00, 0.01, 1.0, 0.01, 100.0, 0.01); // raw=0.57 -> OK
   AddCase(cases, count, "SYNTH_STEP005",  "SYNTH",   10000.0, 1.0, 1.20, 0.01, 1.0, 0.05,  50.0, 0.05); // step=0.05, raw=0.8333 -> 0.80 OK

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
      "case_id", "symbol", "spec_source", "balance", "risk_pct", "sl_distance",
      "tick_size", "tick_value_loss", "vol_min", "vol_max", "vol_step",
      "accepted_mql5", "volume_mql5", "reason_mql5"
   );

   int wrapper_checked = 0;
   int wrapper_mismatch = 0;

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

      if(cases[i].spec_source == "LIVE")
      {
         double w_lots = 0.0;
         string w_reason = "";
         bool w_ok = CalcSymbolRiskLots(
            cases[i].symbol,
            cases[i].balance,
            cases[i].risk_pct,
            cases[i].sl_distance,
            w_lots,
            w_reason
         );
         wrapper_checked++;
         if(w_ok != ok || w_reason != reason || MathAbs(w_lots - lots) > 1e-6)
            wrapper_mismatch++;
      }

      FileWrite(
         fh,
         i + 1,
         cases[i].symbol,
         cases[i].spec_source,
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
   PrintFormat("DONE ExportLotCases | Cases=%d | WrapperChecked=%d WrapperMismatch=%d | MT5 Build=%d | File=Common\\Files\\%s",
               count, wrapper_checked, wrapper_mismatch, mt5_build, InpOutFile);
}
//+------------------------------------------------------------------+