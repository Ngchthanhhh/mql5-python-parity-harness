#ifndef __RISK_LOTS_MQH__
#define __RISK_LOTS_MQH__

//+------------------------------------------------------------------+
//| Helper: infer decimal digits from volume_step (e.g. 0.01 -> 2)   |
//+------------------------------------------------------------------+
int LotStepDigits(const double step)
{
   if(step <= 0.0)
      return 2;
   double s = step;
   int digits = 0;
   while(digits < 8 && MathAbs(s - MathRound(s)) > 1e-9)
   {
      s *= 10.0;
      digits++;
   }
   return digits;
}

//+------------------------------------------------------------------+
//| Risk-based lot sizing with floor-to-step & [min, max] clamping   |
//| Formula:                                                         |
//|   risk_money = balance * (risk_pct / 100.0)                      |
//|   sl_ticks   = sl_distance / tick_size                           |
//|   raw_lots   = risk_money / (sl_ticks * tick_value_loss)         |
//|   floored    = floor(raw_lots / vol_step + 1e-12) * vol_step     |
//| Rejects (returns false) if floored < vol_min (never rounds up).  |
//+------------------------------------------------------------------+
bool CalcRiskLots(
   const double balance,
   const double risk_pct,
   const double sl_distance,
   const double tick_size,
   const double tick_value_loss,
   const double vol_min,
   const double vol_max,
   const double vol_step,
   double &out_lots,
   string &out_reason
)
{
   out_lots = 0.0;
   out_reason = "INVALID_INPUT";

   if(balance <= 0.0 || risk_pct <= 0.0 || sl_distance <= 0.0 ||
      tick_size <= 0.0 || tick_value_loss <= 0.0 ||
      vol_min <= 0.0 || vol_max < vol_min || vol_step <= 0.0)
   {
      return false;
   }

   double risk_money = balance * (risk_pct / 100.0);
   double sl_ticks   = sl_distance / tick_size;
   double denom      = sl_ticks * tick_value_loss;
   if(denom <= 0.0)
      return false;

   double raw_lots   = risk_money / denom;
   double steps      = MathFloor((raw_lots / vol_step) + 1e-12);
   int    digits     = LotStepDigits(vol_step);
   double floored    = NormalizeDouble(steps * vol_step, digits);

   if(floored < vol_min - 1e-12)
   {
      out_lots   = 0.0;
      out_reason = "SKIP_LOT_BELOW_MIN";
      return false;
   }

   if(floored > vol_max + 1e-12)
   {
      out_lots   = NormalizeDouble(vol_max, digits);
      out_reason = "CLAMPED_MAX";
      return true;
   }

   out_lots   = floored;
   out_reason = "OK";
   return true;
}

//+------------------------------------------------------------------+
//| Convenience wrapper querying live symbol specifications          |
//+------------------------------------------------------------------+
bool CalcSymbolRiskLots(
   const string symbol,
   const double balance,
   const double risk_pct,
   const double sl_distance,
   double &out_lots,
   string &out_reason
)
{
   double tick_size       = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   double tick_value_loss = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tick_value_loss <= 0.0)
      tick_value_loss = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);

   double vol_min  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   double vol_max  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   double vol_step = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);

   return CalcRiskLots(
      balance, risk_pct, sl_distance,
      tick_size, tick_value_loss,
      vol_min, vol_max, vol_step,
      out_lots, out_reason
   );
}

#endif
