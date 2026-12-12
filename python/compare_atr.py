from __future__ import annotations

import argparse
from datetime import datetime
import hashlib
from importlib.metadata import PackageNotFoundError, version
import os
import shutil
import sys
import numpy as np
import pandas as pd

from reference_atr import compute_wilder_atr, compute_ta_atr, compute_sma_tr

REQUIRED_TA_VERSION = "0.11.0"

DEFAULT_COMMON = os.path.join(
    os.environ.get("APPDATA", ""),
    "MetaQuotes",
    "Terminal",
    "Common",
    "Files",
    "atr_parity.csv",
)


def check_ta_version() -> str:
    try:
        ta_ver = version("ta")
    except PackageNotFoundError as exc:
        raise RuntimeError("Package 'ta' is not installed. Expected ta==0.11.0.") from exc
    if ta_ver != REQUIRED_TA_VERSION:
        raise RuntimeError(f"Expected ta=={REQUIRED_TA_VERSION}, got ta=={ta_ver}.")
    return ta_ver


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


def main():
    parser = argparse.ArgumentParser(description="Compare MQL5 Wilder ATR against Python reference & ta.")
    parser.add_argument("--csv", default="atr_parity.csv", help="Path to exported CSV from ExportATR.mq5")
    parser.add_argument("--period", type=int, default=14, help="ATR period")
    parser.add_argument("--burnin", type=int, default=300, help="Burn-in bars excluded from parity check")
    parser.add_argument("--tol", type=float, default=1e-8, help="Max allowed absolute diff after burn-in")
    parser.add_argument("--refresh", action="store_true", help="Re-copy CSV from MT5 Common\\Files even if local copy exists")
    args = parser.parse_args()

    ta_ver = check_ta_version()

    common_exists = bool(DEFAULT_COMMON and os.path.exists(DEFAULT_COMMON))
    local_exists = os.path.exists(args.csv)
    if args.refresh:
        if not common_exists:
            raise FileNotFoundError("MT5 Common\\Files\\atr_parity.csv not found for --refresh.")
        shutil.copy2(DEFAULT_COMMON, args.csv)
        print(f"Copied atr_parity.csv from MT5 Common\\Files -> {args.csv}")
    elif not local_exists and common_exists:
        shutil.copy2(DEFAULT_COMMON, args.csv)
        print(f"Copied atr_parity.csv from MT5 Common\\Files -> {args.csv}")

    if not os.path.exists(args.csv):
        raise FileNotFoundError(f"File not found: {args.csv}. Run mql5/Scripts/ExportATR.mq5 in MT5 first.")

    mtime_str = datetime.fromtimestamp(os.path.getmtime(args.csv)).strftime("%Y-%m-%d %H:%M:%S")
    sha_prefix = file_sha256_prefix(args.csv, 16)
    meta = read_meta_header(args.csv)

    df = pd.read_csv(args.csv, comment="#")
    n = len(df)
    if n <= args.burnin + 100:
        raise ValueError(f"Too few bars ({n}) for burn-in {args.burnin}.")
    if "bars" in meta and int(meta["bars"]) != n:
        raise ValueError(f"CSV metadata bars={meta['bars']} != actual rows {n}.")
    if "period" in meta and int(meta["period"]) != args.period:
        raise ValueError(f"CSV metadata period={meta['period']} != --period {args.period}.")

    atr_ref = compute_wilder_atr(df["high"], df["low"], df["close"], period=args.period)
    atr_ta = compute_ta_atr(df["high"], df["low"], df["close"], period=args.period)
    sma_tr = compute_sma_tr(df["high"], df["low"], df["close"], period=args.period)
    atr_mql = df["atr_wilder_mql5"].to_numpy(dtype=np.float64)
    iatr_builtin = df["atr_ima_builtin"].to_numpy(dtype=np.float64)

    b_start = args.period - 1
    b_end = args.burnin
    burnin_diff_ref = np.abs(atr_mql[b_start:b_end] - atr_ref[b_start:b_end])

    post_diff_ref = np.abs(atr_mql[args.burnin:] - atr_ref[args.burnin:])
    post_diff_ta = np.abs(atr_mql[args.burnin:] - atr_ta[args.burnin:])
    ref_vs_ta = np.abs(atr_ref[args.burnin:] - atr_ta[args.burnin:])
    iatr_vs_sma_tr = np.abs(iatr_builtin[args.burnin:] - sma_tr[args.burnin:])

    exceed_ref = int(np.sum(post_diff_ref > args.tol))
    exceed_ta = int(np.sum(post_diff_ta > args.tol))
    max_ref_vs_ta = float(np.max(ref_vs_ta))

    print(f"CSV: {os.path.basename(args.csv)} | mtime={mtime_str} | sha256={sha_prefix}")
    if meta:
        print(
            f"MT5 Metadata: symbol={meta.get('symbol', '?')} | timeframe={meta.get('timeframe', '?')} "
            f"| bars={meta.get('bars', '?')} | period={meta.get('period', '?')} | mt5_build={meta.get('mt5_build', '?')}"
        )
    else:
        raise RuntimeError("Missing '# meta:' header in CSV. Re-run updated ExportATR.mq5 in MT5.")

    print(f"Versions: Python={sys.version.split()[0]} | ta={ta_ver} | numpy={np.__version__} | pandas={pd.__version__}")
    print(f"Total bars: {n} | Burn-in: {args.burnin} | Post-burn-in evaluated: {n - args.burnin}")
    print(f"\n[Burn-in bars {b_start}..{b_end - 1}] MQL5 vs Python ref:")
    print(f"  max_abs_diff  = {np.max(burnin_diff_ref):.12f}")
    print(f"  mean_abs_diff = {np.mean(burnin_diff_ref):.12f}")

    print(f"\n[Post-burn-in bars {args.burnin}..{n - 1}] MQL5 vs Python ref:")
    print(f"  max_abs_diff  = {np.max(post_diff_ref):.12f}")
    print(f"  mean_abs_diff = {np.mean(post_diff_ref):.12f}")
    print(f"  bars > {args.tol:.1e} = {exceed_ref}")

    print(f"\n[Post-burn-in bars {args.burnin}..{n - 1}] MQL5 vs ta.volatility.AverageTrueRange:")
    print(f"  max_abs_diff  = {np.max(post_diff_ta):.12f}")
    print(f"  mean_abs_diff = {np.mean(post_diff_ta):.12f}")
    print(f"  bars > {args.tol:.1e} = {exceed_ta}")
    print(f"  ref vs ta max = {'< 1e-12' if max_ref_vs_ta < 1e-12 else f'{max_ref_vs_ta:.12e}'}")

    print(f"\n[Post-burn-in bars {args.burnin}..{n - 1}] MT5 built-in iATR vs SMA(TR, {args.period}):")
    print(f"  max_abs_diff  = {np.max(iatr_vs_sma_tr):.12f}")
    print(f"  mean_abs_diff = {np.mean(iatr_vs_sma_tr):.12f}")

    passed = (
        (n - args.burnin >= 4000)
        and (np.max(post_diff_ref) <= args.tol)
        and (np.max(post_diff_ta) <= args.tol)
        and (exceed_ref == 0)
        and (exceed_ta == 0)
    )
    print(f"\n>>> RESULT PART A: {'PASS' if passed else 'FAIL'}")
    if not passed:
        sys.exit(1)


if __name__ == "__main__":
    main()