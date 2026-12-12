# Findings: MT5 Built-in `iATR` vs Wilder ATR (`ta==0.11.0`)

## Metadata
- **Symbol / Timeframe**: `XAUUSD, PERIOD_H4` *(from `ExportATR.mq5` CSV `# meta:` header)*
- **Bars evaluated**: `5,000` total (`4,700` post-burn-in after 300-bar warm-up)
- **MT5 Build**: `6380` *(from `ExportATR.mq5` CSV `# meta:` header)*
- **Python environment**: `Python 3.9.13` | `ta==0.11.0` *(verified via `importlib.metadata`)*, `numpy==2.0.2`, `pandas==2.3.3`

## Summary
- **Direct check (`iATR` vs `SMA(TR, 14)`) on 4,700 post-burn-in bars (`bars 300..4999`)**: `|atr_ima_builtin - SMA(TR, 14)|` measured `max_abs_diff = 0.000000000043` (`4.3e-11`) and `mean_abs_diff = 0.000000000025` (`2.5e-11`). *(Bars `0..13` and `14..299` were not evaluated for this comparison, so this result applies strictly to the 4,700 post-burn-in bars.)*
- By contrast, `ta.volatility.AverageTrueRange` computes **Wilder's smoothed ATR** (`ATR[i] = (ATR[i-1]*(N-1) + TR[i]) / N`).
- Self-implemented `CalcWilderATR` (`mql5/Include/WilderATR.mqh`) matches both the Python reference and `ta==0.11.0` within `5.0e-11` (`0.000000000050`, well below `1e-8`) across `4,700` post-burn-in bars (`0` bars exceeding tolerance). Note that `ExportATR.mq5` formats CSV floats with `DoubleToString(..., 10)`, so `5.0e-11` is the 10-decimal-place CSV quantization floor rather than an algorithmic discrepancy.

## Gap Measurements (`|iATR - Wilder ATR|`, post-burn-in `n=4,700`)
Formula for relative gap: `rel_pct = |iATR - Wilder| / Wilder * 100`.
- **Mean absolute gap**: `1.952077` (`6.6357%`)
- **Median absolute gap**: `1.013745`
- **95th percentile gap**: `6.280297`
- **Max absolute gap**: `62.827428` (`36.4956%`)

![Wilder ATR vs MT5 iATR](../figures/atr_gap.png)