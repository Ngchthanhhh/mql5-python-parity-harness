# Pre-Registered Demo Verification Protocol

This document defines the **pre-registered functional verification protocol** for running an MQL5 Expert Advisor on a dedicated hedging demo account under limited daily operating hours and reconciling every signal, order, trailing step, and time-based exit offline.

*(All strategy identifiers, signal rules, parameter values, account numbers, broker/server names, and PnL figures are strictly excluded.)*

## 1. Operational Rules
1. **Code freeze**: Record the SHA-256 hashes of the EA and include files, MT5 build number, and start timestamp before the demo begins. No code edits during the evaluation window.
2. **No manual intervention**: Do not open, close, or modify orders manually. Any forced intervention must be logged with its UTC timestamp and excluded from evaluation.
3. **Uptime logging**: Maintain `uptime.csv` (`start_utc,end_utc`) recording every terminal start and shutdown in UTC.
4. **Duration & restart test**: Run for at least `4` weeks. Perform one deliberate terminal restart while at least one position is open and record `restart_test_utc`.

## 2. Offline Reconciliation Criteria (Pre-Registered)
For each closed H4 bar where `uptime.csv` shows the terminal was continuously running from bar open until at least `max_late_sec` after bar close (all other bars are marked `DOWN_EXCLUDED`):

1. **Signal-to-entry reconciliation**: Recompute the reference signal on the exported closed H4 bars and classify each evaluated bar into `MATCH`, `EXPLAINED_SKIP` (existing same-direction position, max open-position cap reached, or late-bar skip logged in the EA journal), `NO_SIGNAL_NO_ORDER`, `UNEXPLAINED_MISSING`, or `UNEXPECTED_ENTRY`.
2. **Initial SL/TP validation**: Every opened position must carry an initial SL and TP matching the ATR-derived `R` and `RR * R` targets within the pre-registered slippage tolerance.
3. **Position limits**: At no timestamp may open positions exceed `1` per direction or `2` total.
4. **Trailing stop monotonicity**: Every logged trailing-step update must strictly tighten SL (never widen) and match the step-`R` target formula.
5. **Time-based force-close**: Every position closed by the `48`-hour force-close rule must have holding time `>= 48h` and close on the first active tick after `entry_time + 48h` when both the terminal and market are open.
6. **Restart recovery**: After `restart_test_utc`, no duplicate entries, no missed-bar entries, and trailing management resumes on open positions.

## 3. Acceptance Gate
- `UNEXPLAINED_MISSING = 0` and `UNEXPECTED_ENTRY = 0`
- `0` SL/TP tolerance violations, `0` position-limit violations, `0` trailing violations, `0` force-close violations
- Restart recovery check: `PASS`
- **No PnL acceptance criteria** (functional and execution parity only).
