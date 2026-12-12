import os
import sys
import numpy as np
import pandas as pd

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "python")))
from reference_atr import compute_wilder_atr, compute_ta_atr


def test_wilder_atr_hand_calculated_example():
    # TR = [2, 3, 2, 3, 4, 2], period = 3
    # ATR[2] = (2 + 3 + 2) / 3 = 7/3
    # ATR[3] = (7/3 * 2 + 3) / 3 = 23/9
    # ATR[4] = (23/9 * 2 + 4) / 3 = 82/27
    # ATR[5] = (82/27 * 2 + 2) / 3 = 218/81
    high = np.array([10.0, 12.0, 11.0, 13.0, 15.0, 14.0])
    low = np.array([8.0, 9.0, 9.0, 10.0, 11.0, 12.0])
    close = np.array([9.0, 11.0, 10.0, 12.0, 14.0, 13.0])

    got = compute_wilder_atr(high, low, close, period=3)
    assert np.isnan(got[0]) and np.isnan(got[1])
    expected = np.array([7.0 / 3.0, 23.0 / 9.0, 82.0 / 27.0, 218.0 / 81.0])
    np.testing.assert_allclose(got[2:], expected, atol=1e-12)


def test_wilder_atr_matches_ta_library():
    rng = np.random.default_rng(42)
    n = 400
    close = pd.Series(2000.0 + np.cumsum(rng.normal(0.0, 5.0, size=n)))
    high = close + pd.Series(rng.uniform(1.0, 8.0, size=n))
    low = close - pd.Series(rng.uniform(1.0, 8.0, size=n))

    got_ref = compute_wilder_atr(high, low, close, period=14)
    got_ta = compute_ta_atr(high, low, close, period=14)

    np.testing.assert_allclose(got_ref[13:], got_ta[13:], atol=1e-12)
