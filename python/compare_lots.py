from __future__ import annotations

import argparse
from datetime import datetime
from decimal import Decimal, ROUND_FLOOR
import hashlib
from importlib.metadata import PackageNotFoundError, version
import os
import shutil
import sys
import pandas as pd

REQUIRED_REASONS = {"OK", "SKIP_LOT_BELOW_MIN", "CLAMPED_MAX"}

DEFAULT_COMMON = os.path.join(
    os.environ.get("APPDATA", ""),
    "MetaQuotes",
    "Terminal",
    "Common",
    "Files",
    "lot_cases.csv",
)


def read_meta_header(csv_path: str) -> dict[str, str]:
    meta: dict[str, str] = {}
    with open(csv_path, "r", encoding="utf-8", errors="replace") as f:
        for _ in range(5):
            line = f.readline()
            if not line:
                break
            line = line.strip()
            if line.startswith("# meta:"):
                payload = line[len("# meta:"):].strip()
                for part in payload.split("|"):
                    if "=" in part:
                        k, v = part.split("=", 1)
                        meta[k.strip()] = v.strip()
                break
    return meta


def file_sha256_prefix(path: str, length: int = 16) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()[:length]


def calc_risk_lots_decimal(
    balance: Decimal,
    risk_pct: Decimal,
    sl_distance: Decimal,
    tick_size: Decimal,
    tick_value_loss: Decimal,
    vol_min: Decimal,
    vol_max: Decimal,
    vol_step: Decimal,
) -> tuple[bool, Decimal, str]:
    if (
        balance <= 0
        or risk_pct <= 0
        or sl_distance <= 0
        or tick_size <= 0
        or tick_value_loss <= 0
        or vol_min <= 0
        or vol_max < vol_min
        or vol_step <= 0
    ):
        return False, Decimal("0"), "INVALID_INPUT"

    risk_money = balance * (risk_pct / Decimal("100"))
    sl_ticks = sl_distance / tick_size
    denom = sl_ticks * tick_value_loss
    if denom <= 0:
        return False, Decimal("0"), "INVALID_INPUT"

    raw_lots = risk_money / denom
    steps = (raw_lots / vol_step).to_integral_value(rounding=ROUND_FLOOR)
    floored = (steps * vol_step).quantize(vol_step)

    if floored < vol_min:
        return False, Decimal("0"), "SKIP_LOT_BELOW_MIN"
    if floored > vol_max:
        return True, vol_max.quantize(vol_step), "CLAMPED_MAX"
    return True, floored, "OK"


def main():
    parser = argparse.ArgumentParser(description="Verify MQL5 RiskLots parity using Python Decimal.")
    parser.add_argument("--csv", default="lot_cases.csv", help="Path to exported CSV from ExportLotCases.mq5")
    parser.add_argument("--refresh", action="store_true", help="Re-copy CSV from MT5 Common\\Files even if local copy exists")
    args = parser.parse_args()

    common_exists = bool(DEFAULT_COMMON and os.path.exists(DEFAULT_COMMON))
    local_exists = os.path.exists(args.csv)
    if args.refresh:
        if not common_exists:
            raise FileNotFoundError("MT5 Common\\Files\\lot_cases.csv not found for --refresh.")
        shutil.copy2(DEFAULT_COMMON, args.csv)
        print(f"Copied lot_cases.csv from MT5 Common\\Files -> {args.csv}")
    elif not local_exists and common_exists:
        shutil.copy2(DEFAULT_COMMON, args.csv)
        print(f"Copied lot_cases.csv from MT5 Common\\Files -> {args.csv}")

    if not os.path.exists(args.csv):
        raise FileNotFoundError(f"File not found: {args.csv}. Run mql5/Scripts/ExportLotCases.mq5 in MT5 first.")

    mtime_str = datetime.fromtimestamp(os.path.getmtime(args.csv)).strftime("%Y-%m-%d %H:%M:%S")
    sha_prefix = file_sha256_prefix(args.csv, 16)
    meta = read_meta_header(args.csv)
    if not meta:
        raise RuntimeError("Missing '# meta:' header in CSV. Re-run updated ExportLotCases.mq5 in MT5.")

    df = pd.read_csv(args.csv, dtype=str, comment="#")
    n = len(df)
    if "cases" in meta and int(meta["cases"]) != n:
        raise ValueError(f"CSV metadata cases={meta['cases']} != actual rows {n}.")

    mismatches = []
    for _, row in df.iterrows():
        ok_py, lots_py, reason_py = calc_risk_lots_decimal(
            balance=Decimal(row["balance"]),
            risk_pct=Decimal(row["risk_pct"]),
            sl_distance=Decimal(row["sl_distance"]),
            tick_size=Decimal(row["tick_size"]),
            tick_value_loss=Decimal(row["tick_value_loss"]),
            vol_min=Decimal(row["vol_min"]),
            vol_max=Decimal(row["vol_max"]),
            vol_step=Decimal(row["vol_step"]),
        )
        ok_mql = int(row["accepted_mql5"]) == 1
        lots_mql = Decimal(row["volume_mql5"]).quantize(Decimal(row["vol_step"]))
        reason_mql = row["reason_mql5"].strip()

        if ok_py != ok_mql or lots_py != lots_mql or reason_mql != reason_py:
            mismatches.append(
                f"case_id={row['case_id']} ({row['symbol']}): "
                f"MQL=({ok_mql}, {lots_mql}, {reason_mql}) vs PY=({ok_py}, {lots_py}, {reason_py})"
            )

    try:
        pd_ver = version("pandas")
    except PackageNotFoundError:
        pd_ver = pd.__version__

    reason_counts = df["reason_mql5"].value_counts().to_dict()
    source_counts = df["spec_source"].value_counts().to_dict() if "spec_source" in df.columns else {}
    missing_reasons = sorted(REQUIRED_REASONS - set(reason_counts.keys()))
    symbols = sorted(df["symbol"].unique().tolist())

    print(f"CSV: {os.path.basename(args.csv)} | mtime={mtime_str} | sha256={sha_prefix}")
    print(f"MT5 Metadata: cases={meta.get('cases', '?')} | mt5_build={meta.get('mt5_build', '?')}")
    print(f"Versions: Python={sys.version.split()[0]} | pandas={pd_ver}")
    print(f"Symbols ({len(symbols)}): {', '.join(symbols)}")
    print(f"Spec sources: {source_counts}")
    print(f"Total cases evaluated: {n}")
    print(f"Reason distribution: {reason_counts}")
    print(f"Exact matches: {n - len(mismatches)}/{n}")
    if missing_reasons:
        print(f"Missing required boundary reasons: {missing_reasons}")

    if mismatches:
        print("Mismatches:")
        for m in mismatches[:10]:
            print("  " + m)

    passed = (n >= 30) and (len(mismatches) == 0) and (len(missing_reasons) == 0)
    print(f"\n>>> RESULT PART B: {'PASS' if passed else 'FAIL'}")
    if not passed:
        sys.exit(1)


if __name__ == "__main__":
    main()