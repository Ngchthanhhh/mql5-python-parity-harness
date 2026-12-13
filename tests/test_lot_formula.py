from __future__ import annotations

from decimal import Decimal
import os
import sys

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "python")))
from compare_lots import calc_risk_lots_decimal


def test_below_min_rejected_never_rounds_up():
    # balance=1000, risk=0.5% => $5.00; sl=15.0 / 0.01 = 1500 ticks * $1 = $1500/lot
    # raw = 5 / 1500 = 0.003333... -> below 0.01 min -> rejected!
    ok, lots, reason = calc_risk_lots_decimal(
        Decimal("1000"), Decimal("0.5"), Decimal("15.0"),
        Decimal("0.01"), Decimal("1.0"),
        Decimal("0.01"), Decimal("100.0"), Decimal("0.01"),
    )
    assert not ok
    assert lots == Decimal("0")
    assert reason == "SKIP_LOT_BELOW_MIN"


def test_exact_floor_never_rounds_up():
    # balance=10000, risk=1.0% => $100; sl=15.0 / 0.01 = 1500 ticks * $1 = $1500/lot
    # raw = 100 / 1500 = 0.066666... -> floored to 0.06 (never 0.07)
    ok, lots, reason = calc_risk_lots_decimal(
        Decimal("10000"), Decimal("1.0"), Decimal("15.0"),
        Decimal("0.01"), Decimal("1.0"),
        Decimal("0.01"), Decimal("100.0"), Decimal("0.01"),
    )
    assert ok
    assert lots == Decimal("0.06")
    assert reason == "OK"


def test_exact_step_boundary():
    # balance=10000, risk=1.0% => $100; sl=10.0 / 0.01 = 1000 ticks * $1 = $1000/lot
    # raw = 100 / 1000 = 0.10 -> exact step boundary 0.10
    ok, lots, reason = calc_risk_lots_decimal(
        Decimal("10000"), Decimal("1.0"), Decimal("10.0"),
        Decimal("0.01"), Decimal("1.0"),
        Decimal("0.01"), Decimal("100.0"), Decimal("0.01"),
    )
    assert ok
    assert lots == Decimal("0.10")
    assert reason == "OK"


def test_clamped_to_vol_max():
    # balance=5000000, risk=2.0% => $100000; sl=5.0 / 0.01 = 500 ticks * $1 = $500/lot
    # raw = 200 lots -> clamped to 100.00
    ok, lots, reason = calc_risk_lots_decimal(
        Decimal("5000000"), Decimal("2.0"), Decimal("5.0"),
        Decimal("0.01"), Decimal("1.0"),
        Decimal("0.01"), Decimal("100.0"), Decimal("0.01"),
    )
    assert ok
    assert lots == Decimal("100.00")
    assert reason == "CLAMPED_MAX"


def test_invalid_inputs_rejected():
    ok, lots, reason = calc_risk_lots_decimal(
        Decimal("0"), Decimal("0.5"), Decimal("10.0"),
        Decimal("0.01"), Decimal("1.0"),
        Decimal("0.01"), Decimal("100.0"), Decimal("0.01"),
    )
    assert not ok
    assert lots == Decimal("0")
    assert reason == "INVALID_INPUT"