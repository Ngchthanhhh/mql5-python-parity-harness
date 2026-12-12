"""
Wilder ATR reference implementation in Python (numpy/pandas),
SMA(TR, period) reference for MT5 built-in iATR comparison,
and parity wrapper for ta==0.11.0 AverageTrueRange.

Definition (identical to mql5/Include/WilderATR.mqh):
1. TR[0] = high[0] - low[0]
2. TR[i] = max(high[i]-low[i], |high[i]-close[i-1]|, |low[i]-close[i-1]|) for i >= 1
3. Seed: ATR[period - 1] = mean(TR[0 : period])
4. Wilder smoothing: ATR[i] = (ATR[i - 1] * (period - 1) + TR[i]) / period for i >= period
"""

from __future__ import annotations

import numpy as np
import pandas as pd


def compute_true_range(
    high: pd.Series | np.ndarray,
    low: pd.Series | np.ndarray,
    close: pd.Series | np.ndarray,
) -> np.ndarray:
    h = np.asarray(high, dtype=np.float64)
    l = np.asarray(low, dtype=np.float64)
    c = np.asarray(close, dtype=np.float64)
    n = len(c)
    if n == 0:
        return np.empty(0, dtype=np.float64)

    tr = np.empty(n, dtype=np.float64)
    tr[0] = h[0] - l[0]
    if n > 1:
        hl = h[1:] - l[1:]
        hc = np.abs(h[1:] - c[:-1])
        lc = np.abs(l[1:] - c[:-1])
        tr[1:] = np.maximum(hl, np.maximum(hc, lc))
    return tr


def compute_wilder_atr(
    high: pd.Series | np.ndarray,
    low: pd.Series | np.ndarray,
    close: pd.Series | np.ndarray,
    period: int = 14,
) -> np.ndarray:
    n = len(close)
    if period < 1 or n < period:
        raise ValueError(f"Invalid period={period} for n={n} bars.")

    tr = compute_true_range(high, low, close)
    atr = np.full(n, np.nan, dtype=np.float64)
    atr[period - 1] = np.mean(tr[:period])
    for i in range(period, n):
        atr[i] = (atr[i - 1] * (period - 1) + tr[i]) / period
    return atr


def compute_sma_tr(
    high: pd.Series | np.ndarray,
    low: pd.Series | np.ndarray,
    close: pd.Series | np.ndarray,
    period: int = 14,
) -> np.ndarray:
    tr = compute_true_range(high, low, close)
    return pd.Series(tr, dtype=np.float64).rolling(window=period, min_periods=period).mean().to_numpy(dtype=np.float64)


def compute_ta_atr(
    high: pd.Series,
    low: pd.Series,
    close: pd.Series,
    period: int = 14,
) -> np.ndarray:
    from ta.volatility import AverageTrueRange

    ind = AverageTrueRange(
        high=pd.Series(high, dtype=np.float64),
        low=pd.Series(low, dtype=np.float64),
        close=pd.Series(close, dtype=np.float64),
        window=period,
        fillna=False,
    )
    return ind.average_true_range().to_numpy(dtype=np.float64)
