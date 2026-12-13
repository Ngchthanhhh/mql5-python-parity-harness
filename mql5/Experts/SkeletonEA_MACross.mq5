//+------------------------------------------------------------------+
//| SkeletonEA_MACross.mq5                                           |
//| Technical safety skeleton only (dummy EMA cross on closed bars). |
//| NOT a trading strategy. Do NOT use for live trading.             |
//| No martingale, no grid, no pyramiding/averaging.                 |
//+------------------------------------------------------------------+
#property copyright "mql5-python-parity-harness"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
#include <WilderATR.mqh>
#include <RiskLots.mqh>

input group "=== Execution & Risk ==="
input long   InpMagic              = 990001; // Magic number (max 1 pos per magic)
input double InpRiskPct            = 0.5;    // Risk % per trade (conservative default)
input int    InpMaxSpreadPoints    = 500;    // Max allowed spread (points)
input int    InpSlModifyCooldownS  = 5;      // Cooldown (sec) after failed SL modify

input group "=== Dummy EMA Signal (Example Only) ==="
input int    InpFastEmaPeriod      = 12;     // Fast EMA period
input int    InpSlowEmaPeriod      = 26;     // Slow EMA period

input group "=== ATR Stop/Target (WilderATR.mqh) ==="
input int    InpAtrPeriod          = 14;     // Wilder ATR period
input int    InpAtrLookback        = 400;    // Closed bars for ATR warm-up
input double InpSlAtrMult          = 2.0;    // SL distance = ATR * mult
input double InpTpAtrMult          = 3.0;    // TP distance = ATR * mult

CTrade   g_trade;
int      g_fast_handle  = INVALID_HANDLE;
int      g_slow_handle  = INVALID_HANDLE;
datetime g_last_bar_t   = 0;
datetime g_sl_fail_time = 0;
bool     g_is_hedging   = false;

// Counters for signal == opened + total_skips identity
int g_signals            = 0;
int g_orders_opened      = 0;
int g_skip_trade_dis     = 0;
int g_skip_max_pos       = 0;
int g_skip_sl_cooldown   = 0;
int g_skip_spread        = 0;
int g_skip_atr_invalid   = 0;
int g_skip_stops_level   = 0;
int g_skip_freeze_level  = 0;
int g_skip_lot_below_min = 0;
int g_skip_order_err     = 0;

ENUM_ORDER_TYPE_FILLING ResolveFillingMode(const string symbol)
{
   long filling = SymbolInfoInteger(symbol, SYMBOL_FILLING_MODE);
   if((filling & SYMBOL_FILLING_FOK) != 0)
      return ORDER_FILLING_FOK;
   if((filling & SYMBOL_FILLING_IOC) != 0)
      return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
}

int CountOpenPositions()
{
   int count = 0;
   int total = PositionsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      long p_magic = PositionGetInteger(POSITION_MAGIC);
      if(g_is_hedging)
      {
         if(p_magic == InpMagic)
            count++;
      }
      else
      {
         count++;
      }
   }
   return count;
}

void RecordSkip(const string code, const string detail)
{
   if(code == "SKIP_TRADE_DISABLED")       g_skip_trade_dis++;
   else if(code == "SKIP_MAX_POSITIONS")   g_skip_max_pos++;
   else if(code == "SKIP_SL_COOLDOWN")     g_skip_sl_cooldown++;
   else if(code == "SKIP_SPREAD")          g_skip_spread++;
   else if(code == "SKIP_ATR_INVALID")     g_skip_atr_invalid++;
   else if(code == "SKIP_STOPS_LEVEL")     g_skip_stops_level++;
   else if(code == "SKIP_FREEZE_LEVEL")    g_skip_freeze_level++;
   else if(code == "SKIP_LOT_BELOW_MIN")   g_skip_lot_below_min++;
   else                                    g_skip_order_err++;

   PrintFormat("[%s] %s | bar=%s", code, detail, TimeToString(iTime(_Symbol, _Period, 1), TIME_DATE | TIME_MINUTES));
}

int OnInit()
{
   if(InpRiskPct <= 0.0 || InpFastEmaPeriod < 2 || InpSlowEmaPeriod <= InpFastEmaPeriod ||
      InpAtrPeriod < 1 || InpAtrLookback < InpAtrPeriod + 100 || InpSlAtrMult <= 0.0 || InpTpAtrMult <= 0.0)
   {
      Print("ERROR: Invalid input parameters.");
      return(INIT_PARAMETERS_INCORRECT);
   }

   ENUM_ACCOUNT_MARGIN_MODE margin_mode = (ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   g_is_hedging = (margin_mode == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);

   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetTypeFilling(ResolveFillingMode(_Symbol));

   g_fast_handle = iMA(_Symbol, _Period, InpFastEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   g_slow_handle = iMA(_Symbol, _Period, InpSlowEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(g_fast_handle == INVALID_HANDLE || g_slow_handle == INVALID_HANDLE)
   {
      PrintFormat("ERROR: Failed to create iMA handles (%d).", GetLastError());
      return(INIT_FAILED);
   }

   PrintFormat("INIT SkeletonEA_MACross | Symbol=%s | TF=%s | Mode=%s | RiskPct=%.2f | Magic=%I64d",
               _Symbol, EnumToString(_Period), (g_is_hedging ? "HEDGING" : "NETTING"), InpRiskPct, InpMagic);
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   if(g_fast_handle != INVALID_HANDLE)
      IndicatorRelease(g_fast_handle);
   if(g_slow_handle != INVALID_HANDLE)
      IndicatorRelease(g_slow_handle);

   int total_skips = g_skip_trade_dis + g_skip_max_pos + g_skip_sl_cooldown +
                     g_skip_spread + g_skip_atr_invalid + g_skip_stops_level +
                     g_skip_freeze_level + g_skip_lot_below_min + g_skip_order_err;
   string id_ok = (g_signals == g_orders_opened + total_skips) ? "YES" : "NO";

   PrintFormat(
      "SUMMARY SkeletonEA_MACross | Signals=%d | Opened=%d | Skipped=%d | IdentityOK=%s | "
      "SKIP_TRADE_DISABLED=%d | SKIP_MAX_POSITIONS=%d | SKIP_SL_COOLDOWN=%d | SKIP_SPREAD=%d | "
      "SKIP_ATR_INVALID=%d | SKIP_STOPS_LEVEL=%d | SKIP_FREEZE_LEVEL=%d | SKIP_LOT_BELOW_MIN=%d | SKIP_ORDER_REJECTED=%d",
      g_signals, g_orders_opened, total_skips, id_ok,
      g_skip_trade_dis, g_skip_max_pos, g_skip_sl_cooldown, g_skip_spread,
      g_skip_atr_invalid, g_skip_stops_level, g_skip_freeze_level, g_skip_lot_below_min, g_skip_order_err
   );
}

void OnTick()
{
   datetime bar0_time = iTime(_Symbol, _Period, 0);
   if(bar0_time == 0 || bar0_time == g_last_bar_t)
      return;
   g_last_bar_t = bar0_time;

   // 1. Dummy EMA cross on closed bars (shift 1 and shift 2)
   double fast[2], slow[2];
   ArraySetAsSeries(fast, true);
   ArraySetAsSeries(slow, true);
   if(CopyBuffer(g_fast_handle, 0, 1, 2, fast) != 2 ||
      CopyBuffer(g_slow_handle, 0, 1, 2, slow) != 2)
   {
      return;
   }

   int signal = 0; // +1 BUY, -1 SELL
   if(fast[1] <= slow[1] && fast[0] > slow[0])
      signal = 1;
   else if(fast[1] >= slow[1] && fast[0] < slow[0])
      signal = -1;

   if(signal == 0)
      return;

   g_signals++;

   // 2. Symbol trade mode check
   long trade_mode = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(trade_mode == SYMBOL_TRADE_MODE_DISABLED)
   {
      RecordSkip("SKIP_TRADE_DISABLED", "Symbol trade mode disabled");
      return;
   }

   // 3. Enforce max 1 open position per magic (no martingale / grid / pyramiding)
   if(CountOpenPositions() >= 1)
   {
      RecordSkip("SKIP_MAX_POSITIONS", "Open position limit (1) reached");
      return;
   }

   // 4. SL modification cooldown check
   if(g_sl_fail_time > 0 && (TimeCurrent() - g_sl_fail_time) < InpSlModifyCooldownS)
   {
      RecordSkip("SKIP_SL_COOLDOWN", "Waiting SL modification cooldown");
      return;
   }

   // 5. Spread check
   long spread_pts = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread_pts > InpMaxSpreadPoints)
   {
      RecordSkip("SKIP_SPREAD", StringFormat("spread=%I64d > max=%d", spread_pts, InpMaxSpreadPoints));
      return;
   }

   // 6. Compute Wilder ATR on closed bars (shift 1..InpAtrLookback)
   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   int copied = CopyRates(_Symbol, _Period, 1, InpAtrLookback, rates);
   if(copied < InpAtrLookback)
   {
      RecordSkip("SKIP_ATR_INVALID", StringFormat("Copied bars=%d < %d", copied, InpAtrLookback));
      return;
   }

   double h[], l[], c[], atr[];
   ArrayResize(h, copied);
   ArrayResize(l, copied);
   ArrayResize(c, copied);
   for(int i = 0; i < copied; i++)
   {
      h[i] = rates[i].high;
      l[i] = rates[i].low;
      c[i] = rates[i].close;
   }

   if(!CalcWilderATR(h, l, c, copied, InpAtrPeriod, atr))
   {
      RecordSkip("SKIP_ATR_INVALID", "CalcWilderATR returned false");
      return;
   }

   double atr_val = atr[copied - 1];
   if(atr_val == EMPTY_VALUE || atr_val <= 0.0)
   {
      RecordSkip("SKIP_ATR_INVALID", "ATR value invalid");
      return;
   }

   // 7. Compute SL / TP & validate STOPS_LEVEL / FREEZE_LEVEL
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double pt  = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int    dg  = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   long stops_pts  = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long freeze_pts = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   double min_stop_dist   = (double)stops_pts * pt;
   double min_freeze_dist = (double)freeze_pts * pt;

   double sl_dist = atr_val * InpSlAtrMult;
   double tp_dist = atr_val * InpTpAtrMult;

   if(sl_dist <= min_stop_dist || tp_dist <= min_stop_dist)
   {
      RecordSkip("SKIP_STOPS_LEVEL", StringFormat("sl=%.5f tp=%.5f <= stops_level=%.5f", sl_dist, tp_dist, min_stop_dist));
      return;
   }

   if(min_freeze_dist > 0.0 && (sl_dist <= min_freeze_dist || tp_dist <= min_freeze_dist))
   {
      RecordSkip("SKIP_FREEZE_LEVEL", StringFormat("sl=%.5f tp=%.5f <= freeze_level=%.5f", sl_dist, tp_dist, min_freeze_dist));
      return;
   }

   double entry = (signal > 0) ? ask : bid;
   double sl    = NormalizeDouble((signal > 0) ? (entry - sl_dist) : (entry + sl_dist), dg);
   double tp    = NormalizeDouble((signal > 0) ? (entry + tp_dist) : (entry - tp_dist), dg);

   // 8. Risk-based lot sizing (never rounds up above risk)
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double lots    = 0.0;
   string lot_reason = "";
   if(!CalcSymbolRiskLots(_Symbol, balance, InpRiskPct, MathAbs(entry - sl), lots, lot_reason))
   {
      RecordSkip(lot_reason, StringFormat("balance=%.2f risk=%.2f%% sl_dist=%.5f", balance, InpRiskPct, MathAbs(entry - sl)));
      return;
   }

   // 9. Execute order with explicit SL & TP
   g_trade.SetTypeFilling(ResolveFillingMode(_Symbol));
   bool sent = (signal > 0)
      ? g_trade.Buy(lots, _Symbol, ask, sl, tp, "SkeletonEA_MACross")
      : g_trade.Sell(lots, _Symbol, bid, sl, tp, "SkeletonEA_MACross");

   if(sent)
   {
      g_orders_opened++;
   }
   else
   {
      uint rc = g_trade.ResultRetcode();
      if(rc == TRADE_RETCODE_INVALID_STOPS)
         RecordSkip("SKIP_STOPS_LEVEL", StringFormat("OrderSend retcode=%u", rc));
      else if(rc == TRADE_RETCODE_FROZEN)
         RecordSkip("SKIP_FREEZE_LEVEL", StringFormat("OrderSend frozen retcode=%u", rc));
      else
         RecordSkip("SKIP_ORDER_REJECTED", StringFormat("OrderSend retcode=%u (%s)", rc, g_trade.ResultRetcodeDescription()));
   }
}
//+------------------------------------------------------------------+