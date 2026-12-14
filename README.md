# mql5-python-parity-harness

[![Python Reference Tests](https://github.com/Ngchthanhhh/mql5-python-parity-harness/actions/workflows/tests.yml/badge.svg)](https://github.com/Ngchthanhhh/mql5-python-parity-harness/actions/workflows/tests.yml)

Public verification harness demonstrating numerical parity between MQL5 implementations and Python reference libraries (`ta==0.11.0`), without exposing private trading strategies, signal pools, or broker market data.

> **Note**: MQL5 code cannot be compiled in GitHub Actions CI; CI runs `pytest` on the Python reference implementations and unit tests only.

## Pre-Registered Acceptance Criteria
1. **Part A (Wilder ATR)**: `max_abs_diff <= 1e-8` after a 300-bar burn-in on `>= 4,000` bars; `0` bars exceeding tolerance. (**PASS**)
2. **Part B (Risk-based Lots)**: `100%` exact match across `>= 30` test cases (including min/max boundary cases). (**PASS — `43/43`**)
3. **Part C (Custom Indicator)**: Indicator buffer matches `atr_wilder_mql5` within the same threshold as (1). (**PASS — `2.84e-10 <= 1e-8`**)
4. **Part D (Safe EA Skeleton)**: Compiles in MetaEditor with `0 errors, 0 warnings`; completes a 1-month Strategy Tester run (`Every tick based on real ticks`) with reason codes logged for every skipped trade. (**PASS**) *(No PnL criteria; technical safety skeleton only, dummy EMA cross, not for live trading.)*
5. **Unit Tests / CI**: `pytest` passes on hand-calculated reference examples and stays green in CI. (**PASS (CI)**)
   - *CI environment*: GitHub Actions `ubuntu-latest` (`Python 3.11`), `pytest -v` (`9 passed`; `ta==0.11.0`, `requirements.txt` unpinned for `numpy`/`pandas`/`pytest`).

## Part A Run Results & Metadata
- **Symbol / Timeframe / Bars**: `XAUUSD / PERIOD_H4 / 5,000 bars (4,700 post-burn-in)` *(from `ExportATR.mq5` `# meta:` header)*
- **Environment**: `MT5 Build 6380` *(from `ExportATR.mq5`)* | `Python 3.9.13` | `ta==0.11.0` *(from `importlib.metadata`)*, `numpy==2.0.2`, `pandas==2.3.3`
- **Wilder ATR Parity (`mql5/Include/WilderATR.mqh` vs Python `ta` / reference)**:
  - Burn-in (`bars 13..299`): `max_abs_diff = 5.0e-11` (`0.000000000050`), `mean_abs_diff = 2.4e-11`
  - Post-burn-in (`bars 300..4999`): `max_abs_diff = 5.0e-11` (`0.000000000050`), `mean_abs_diff = 2.5e-11`
  - Python reference vs `ta.volatility.AverageTrueRange`: `max_abs_diff < 1e-12`
  - Bars `> 1e-8`: `0` (both reference and `ta`) (**PASS**)
  - *Note: `5.0e-11` is the 10-decimal-place CSV quantization floor from `DoubleToString(..., 10)` in `ExportATR.mq5`, not an algorithmic error.*
- **Built-in `iATR` vs `SMA(TR, 14)` (post-burn-in `bars 300..4999`)**: `max_abs_diff = 4.3e-11`, `mean_abs_diff = 2.5e-11`.
- **Built-in `iATR` vs Wilder ATR Gap**: See [`docs/FINDINGS_iATR.md`](docs/FINDINGS_iATR.md).

![Wilder ATR vs MT5 iATR](figures/atr_gap.png)

## Part B Run Results & Metadata (Risk-Based Lots)
- **Initial grid run (`sha256=882604b1a8414d46`)**: `36/36` exact matches (`20` `OK`, `16` `SKIP_LOT_BELOW_MIN`, `0` `CLAMPED_MAX` — grid did not reach `vol_max`).
- **Expanded boundary run (`sha256=f6fcc53127802f49`, `MT5 Build 6380`)**: Added `7` synthetic boundary/epsilon cases (`CLAMPED_MAX`, exact `vol_max`, exact `vol_min`, just below `vol_min`, epsilon `0.29` & `0.57`, and `vol_step=0.05`) -> **`43` cases evaluated** (`36` `LIVE` + `7` `SYNTH` across `EURUSD`, `USDJPY`, `XAUUSD`, `SYNTH_BOUNDARY`, `SYNTH_EPSILON`, `SYNTH_STEP005`).
- **Reason distribution**: `25` `OK`, `17` `SKIP_LOT_BELOW_MIN`, `1` `CLAMPED_MAX`.
- **Wrapper parity (`CalcSymbolRiskLots` vs `CalcRiskLots`)**: `36/36` live cases (`lots within 1e-6, identical reason`; `WrapperMismatch=0`).
- **Parity (`mql5/Include/RiskLots.mqh` vs Python `Decimal`)**: `43/43` exact matches (**PASS**). MQL5 floors in IEEE `double` with a `+1e-12` epsilon while Python uses exact `Decimal` floor; the `0.29` and `0.57` cases specifically exercise that floating-point boundary. *(Limitation: unlike Part A's independent `ta` library, both MQL5 and Python lot calculators were written from the same specification.)*

## Part C Run Results & Metadata (Custom Indicator Wrapper)
- **Symbol / Timeframe / Bars**: `XAUUSD / PERIOD_H4 / 5,000 total bars (300 burn-in, 4,700 evaluated)` | `MT5 Build 6380` *(from `VerifyATRIndicator.mq5`)*
- **Indicator Buffer vs `CalcWilderATR` (`mql5/Indicators/WilderATR_Indicator.mq5`)**:
  - Post-burn-in `max_abs_diff = 2.84e-10` (`0.000000000284 <= 1e-8`, observed at `at_idx=300`, `last_bar_diff < 1e-12`)
  - Post-burn-in `mean_abs_diff ≈ 1e-12`
  - Bars `> 1e-8`: `0` (**PASS**)
  - Same-seed diagnostic (`ChartBars=11,053` full history): `SameSeed_max_diff < 1e-15` *(diagnostic added after the primary run; primary value reproduced identically)*.
- *Scope note: Both `WilderATR_Indicator.mq5` and `VerifyATRIndicator.mq5` invoke `WilderATR.mqh`, so Part C verifies the `OnCalculate`/buffer wrapper rather than providing a second independent check against Python (the `ArrayGetAsSeries` fallback branch is unexercised when MT5 passes non-series arrays).*

## Part D Run Results & Metadata (Safe EA Skeleton)
- **Disclaimer**: `mql5/Experts/SkeletonEA_MACross.mq5` is a **technical safety skeleton only** (dummy `12/26` EMA cross on closed bars, `InpRiskPct=0.5`, max 1 position per magic, always SL/TP via `WilderATR.mqh`, lot sizing via `RiskLots.mqh`, no martingale/grid/averaging). It is **not a trading strategy**, **not recommended for live trading**, and **no tester PnL results are published**.
- **Scope note**: SL-modification cooldown is **not implemented** in this skeleton because it does not modify SL after entry. Known log-label quirk: invalid-input skips print `[INVALID_INPUT]` in the Journal while the summary counter is named `SKIP_INVALID_INPUT` (retained as-is to preserve the pre-run `v1.01` log).
- **Compile**: `0 errors, 0 warnings` in MetaEditor (`v1.01`).
- **Tester Run 1 (`EA v1.00`, `Deposit 3,000 USD`, `XAUUSD / H4 / 2026.10.05 - 2026.12.10 / Every tick based on real ticks / InpRiskPct=0.5`)**: `Signals=9 | Opened=0 | Skipped=9 | IdentityOK=YES` (`SKIP_LOT_BELOW_MIN=9`), confirming lot rejection without rounding above risk.
- **Tester Run 2 (`EA v1.01` - cooldown removed, `[OPEN]` log, `SKIP_INVALID_INPUT` counter, `fast`/`slow` arrays dynamic (signal count unchanged, 9 vs 9); `Deposit 50,000 USD`, same period, model, and `InpRiskPct=0.5`)**: `Signals=9 | Opened=5 | Skipped=4 | IdentityOK=YES` (`SKIP_MAX_POSITIONS=4`), exercising order placement with explicit SL/TP (`[OPEN]` logs) and the 1-position-per-magic guard.
- **Unexercised branches**: `SKIP_TRADE_DISABLED`, `SKIP_SPREAD`, `SKIP_ATR_INVALID`, `SKIP_STOPS_LEVEL`, `SKIP_FREEZE_LEVEL`, `SKIP_INVALID_INPUT`, and `SKIP_ORDER_REJECTED` remained `0` across both runs; these guard paths are verified by code inspection rather than live Tester triggers.

## Quick Start
See [`docs/HOW_TO_RUN.md`](docs/HOW_TO_RUN.md).

See also: [`quant-validation-toolkit`](https://github.com/Ngchthanhhh/quant-validation-toolkit) (statistical validation & backtest overfitting toolkit).

---
*Transparency: Specifications and acceptance criteria were authored by the repository owner; code was LLM-assisted and verified against Python reference outputs and unit tests.*