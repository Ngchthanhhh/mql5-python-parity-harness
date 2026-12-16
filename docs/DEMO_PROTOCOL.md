# Pre-Registered Demo Verification Protocol

This document defines the **pre-registered functional verification protocol** for running an MQL5 Expert Advisor on a dedicated hedging demo account under limited daily operating hours and reconciling every signal, order, trailing step, and time-based exit offline.

*(All strategy identifiers, signal rules, parameter values, account numbers, broker/server names, and PnL figures are strictly excluded.)*

## 1. Operational Rules

1. **Code freeze**: Record the SHA-256 hashes of the EA and include files, MT5 build number, and start timestamp before the demo begins. No code edits during the evaluation window.

2. **No manual intervention**: Do not open, close, or modify orders manually. Any forced intervention must be logged with its UTC timestamp and excluded from evaluation.

3. **Uptime logging**: Maintain `uptime.csv` (`start_utc,end_utc`) recording every terminal start and shutdown in UTC. Open sessions must have `end_utc` filled at data export time.

4. **Duration & restart test**: Run for at least `4` weeks. Perform one deliberate terminal restart while at least one position is open (and at least `30` minutes away from any H4 bar close) and record `restart_test_utc`.

## 2. Offline Reconciliation Criteria (Pre-Registered)

For each closed H4 bar, let `eval_start_utc` be the bar close time—or, for a week-open bar, the `m1_first_time` logged by the `WEEK_OPEN` journal event. A bar is evaluated only if `uptime.csv` shows the terminal was continuously running over `[eval_start_utc - 300s, eval_start_utc + max_late_sec]` (all other bars are marked `DOWN_EXCLUDED`):

1. **Signal-to-entry reconciliation**: Recompute the reference signal on the exported closed H4 bars and classify each evaluated bar into `MATCH`, `EXPLAINED_SKIP` (existing same-direction position, max open-position cap reached, or late-bar skip logged in the EA journal), `NO_SIGNAL_NO_ORDER`, `UNEXPLAINED_MISSING`, or `UNEXPECTED_ENTRY`. At each `MATCH`, verify logged ATR (`±1e-4`) and vote counts match the reference engine.

2. **Initial SL/TP validation**: Every opened position must carry an initial SL and TP (from the earliest same-direction opening order) matching the ATR-derived `R` and `RR * R` targets within `±0.50` price units.

3. **Position limits**: At no timestamp may open positions exceed `1` per direction or `2` total.

4. **Trailing stop monotonicity**: Every logged trailing-step update must strictly tighten SL (never widen) and match the step-`R` target formula within `±0.05` price units.

5. **Time-based force-close**: Every position closed by the `48`-hour force-close rule must have holding time `>= 48h` and close within `300s` (`force_close_grace_sec`) of `max(entry_time + 48h, next_market_open)` when the terminal is up; any position held past `effective_due_time + 300s` while the terminal is up without force-close is flagged as a violation.

6. **Restart recovery**: At `restart_test_utc`, at least one position must be open (otherwise `NOT_TESTED`); within `15` minutes after `restart_test_utc`, no duplicate or unexpected entries may occur, and trailing management resumes on open positions.

## 3. Acceptance Gate

* Minimum sample threshold: `EVALUATED >= 80` H4 bars and `MATCH >= 1` (and `restart_recovery_status != NOT_TESTED` if `restart_test_utc` is provided); otherwise verdict is `INCONCLUSIVE`

* `UNEXPLAINED_MISSING = 0` and `UNEXPECTED_ENTRY = 0`

* `0` SL/TP tolerance violations (`±0.50`), `0` ATR/vote mismatches, `0` position-limit violations, `0` trailing violations (`±0.05`), `0` force-close violations (`300s` grace)

* Restart recovery check: `PASS`

* **No PnL acceptance criteria** (functional and execution parity only).