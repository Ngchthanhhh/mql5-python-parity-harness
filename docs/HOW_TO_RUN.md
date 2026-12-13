# How to Run (Parts A – C)

## Setup
1. Copy `mql5/Include/WilderATR.mqh` and `mql5/Include/RiskLots.mqh` into MT5 `MQL5/Include/`.
2. Copy `mql5/Scripts/ExportATR.mq5`, `mql5/Scripts/ExportLotCases.mq5`, and `mql5/Scripts/VerifyATRIndicator.mq5` into `MQL5/Scripts/`, and `mql5/Indicators/WilderATR_Indicator.mq5` into `MQL5/Indicators/`. Open each `.mq5` in MetaEditor and press `F7` to compile (`0 errors, 0 warnings`).
3. In the repo root:
   ```bash
   pip install -r requirements.txt
   ```

## Part A: Wilder ATR Parity
1. Run `ExportATR` on an `XAUUSD, H4` chart. It writes `Common\Files\atr_parity.csv` with a `# meta:` header (no account/broker metadata).
2. Run:
   ```bash
   python python/compare_atr.py --refresh
   python python/plot_atr_gap.py
   ```

## Part B: Risk-Based Lot Sizing Parity
1. Run `ExportLotCases` on a chart. It writes `Common\Files\lot_cases.csv` (grid cases using live specs when the symbol is available + `7` fixed synthetic cases with a `# meta:` header; no account/broker metadata).
2. Run:
   ```bash
   python python/compare_lots.py --refresh
   ```

## Part C: Custom Indicator Parity
1. Ensure `WilderATR_Indicator.mq5` is compiled in `MQL5/Indicators/`.
2. Run `VerifyATRIndicator` on the `XAUUSD, H4` chart and verify `RESULT=PASS` (`max_abs_diff <= 1e-8`, `exceed=0`) in the **Experts** tab.

## Unit Tests
```bash
pytest -v
```