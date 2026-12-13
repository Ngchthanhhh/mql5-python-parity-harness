# mql5-python-parity-harness

Public verification harness demonstrating numerical parity between MQL5 implementations and Python reference libraries (`ta==0.11.0`), without exposing private trading strategies, signal pools, or broker market data.

> **Note**: MQL5 code cannot be compiled in GitHub Actions CI; CI runs `pytest` on the Python reference implementations and unit tests only.

## Pre-Registered Acceptance Criteria
1. **Part A (Wilder ATR)**: `max_abs_diff <= 1e-8` after a 300-bar burn-in on `>= 4,000` bars; `0` bars exceeding tolerance. (**PASS**)
2. **Part B (Risk-based Lots)**: `100%` exact match across `>= 30` test cases (including min/max boundary cases). (**PASS — `36/36`**)
3. **Part C (Custom Indicator)**: Indicator buffer matches `atr_wilder_mql5` within the same threshold as (1). *(Pending)*
4. **Part D (Safe EA Skeleton)**: Compiles in MetaEditor with `0 errors, 0 warnings`; completes a 1-month Strategy Tester run (`Every tick based on real ticks`) with reason codes logged for every skipped trade. *(No PnL criteria; technical safety skeleton only, dummy EMA cross, not for live trading.)*
5. **Unit Tests / CI**: `pytest` passes on hand-calculated reference examples and stays green in CI. (**PASS (local; CI pending push)**)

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
- **Cases evaluated**: `36` cases across `3` symbols (`EURUSD`, `USDJPY`, `XAUUSD`) *(from `ExportLotCases.mq5` `# meta:` header, `MT5 Build 6380`, `sha256=882604b1a8414d46`)*
- **Reason distribution**: `20` `OK`, `16` `SKIP_LOT_BELOW_MIN` *(max-volume clamping verified separately in `tests/test_lot_formula.py::test_clamped_to_vol_max`)*
- **Parity (`mql5/Include/RiskLots.mqh` vs Python `Decimal`)**: `36/36` exact matches (**PASS**)

## Quick Start
See [`docs/HOW_TO_RUN.md`](docs/HOW_TO_RUN.md).

---
*Transparency: Specifications and acceptance criteria were authored by the repository owner; code was LLM-assisted and verified against Python reference outputs and unit tests.*