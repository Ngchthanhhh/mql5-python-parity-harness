# How to Run (Part A)

## Setup
1. Copy `mql5/Include/WilderATR.mqh` into MT5 `MQL5/Include/`.
2. Copy `mql5/Scripts/ExportATR.mq5` into `MQL5/Scripts/`, open in MetaEditor, and press `F7` to compile (`0 errors, 0 warnings`).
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

## Unit Tests
```bash
pytest -v
```