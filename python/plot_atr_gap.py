from __future__ import annotations
import hashlib
import argparse
import os
import numpy as np
import pandas as pd
import matplotlib.pyplot as plt


def main():
    parser = argparse.ArgumentParser(description="Analyze and plot MT5 built-in iATR vs Wilder ATR gap.")
    parser.add_argument("--csv", default="atr_parity.csv", help="Path to exported CSV from ExportATR.mq5")
    parser.add_argument("--burnin", type=int, default=300, help="Burn-in bars to skip")
    parser.add_argument("--out", default=os.path.join("figures", "atr_gap.png"), help="Output figure path")
    args = parser.parse_args()

    df = pd.read_csv(args.csv, comment="#")
    sha = hashlib.sha256(open(args.csv, "rb").read()).hexdigest()[:16]
    print(f"CSV: {os.path.basename(args.csv)} | sha256={sha}")
    sub = df.iloc[args.burnin:].copy().reset_index(drop=True)

    wilder = sub["atr_wilder_mql5"].to_numpy(dtype=np.float64)
    builtin = sub["atr_ima_builtin"].to_numpy(dtype=np.float64)
    abs_gap = np.abs(builtin - wilder)
    rel_pct = (abs_gap / np.where(wilder > 0, wilder, np.nan)) * 100.0

    print(f"Evaluated bars (post-burn-in {args.burnin}): {len(sub)}")
    print(f"  mean_abs_gap   = {np.mean(abs_gap):.6f}")
    print(f"  median_abs_gap = {np.median(abs_gap):.6f}")
    print(f"  p95_abs_gap    = {np.percentile(abs_gap, 95):.6f}")
    print(f"  max_abs_gap    = {np.max(abs_gap):.6f}")
    print(f"  mean_rel_pct   = {np.nanmean(rel_pct):.4f}%")
    print(f"  max_rel_pct    = {np.nanmax(rel_pct):.4f}%")

    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    fig, axes = plt.subplots(2, 1, figsize=(10, 7), gridspec_kw={"height_ratios": [1.3, 1.0]})

    x = np.arange(len(sub))
    axes[0].plot(x, wilder, label="Wilder ATR (MQL5 / ta parity)", linewidth=1.2)
    axes[0].plot(x, builtin, label="MT5 Built-in iATR (SMA of TR)", linewidth=1.0, alpha=0.8)
    axes[0].set_title(f"Wilder ATR vs MT5 Built-in iATR (n={len(sub)} bars post-burn-in)")
    axes[0].set_ylabel("ATR (price units)")
    axes[0].legend(loc="upper left")
    axes[0].grid(alpha=0.25)

    axes[1].hist(abs_gap, bins=50, edgecolor="black", alpha=0.75)
    axes[1].axvline(np.mean(abs_gap), color="red", linestyle="--", linewidth=1.4, label=f"Mean = {np.mean(abs_gap):.3f}")
    axes[1].axvline(np.max(abs_gap), color="darkred", linestyle=":", linewidth=1.4, label=f"Max = {np.max(abs_gap):.3f}")
    axes[1].set_title("Distribution of |MT5 iATR - Wilder ATR|")
    axes[1].set_xlabel("Absolute difference (price units)")
    axes[1].set_ylabel("Bar count")
    axes[1].legend(loc="upper right")
    axes[1].grid(alpha=0.25)

    plt.tight_layout()
    plt.savefig(args.out, dpi=150)
    plt.close(fig)
    print(f"Saved figure -> {args.out}")


if __name__ == "__main__":
    main()
