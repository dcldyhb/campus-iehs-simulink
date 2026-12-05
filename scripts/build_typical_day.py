#!/usr/bin/env python3
"""Package BDG2 Crow (3 buildings) + NASA POWER solar irradiance for a chosen typical day
into clean CSV, JSON metadata, and (if scipy is installed) MAT format for MATLAB/Simulink.

Usage (from project/ directory):
    python3 scripts/build_typical_day.py
"""

import csv
import json
from datetime import datetime, timedelta
from pathlib import Path
from statistics import mean

# ---------------- Configuration ----------------
TARGET_SITE = "Crow"
TARGET_DATE = "2016-03-18"  # Clear cold heating-season weekday (peak G = 750.35 W/m^2)
BUILDINGS = [
    ("Zone1_Academic", "Crow_education_Keisha"),   # 14,173 sqm -> IEEE 33 Zone 1 & HeatNet H4
    ("Zone2_Lab",      "Crow_education_Omer"),     # 11,857 sqm -> IEEE 33 Zone 2 & HeatNet H5
    ("Zone3_DormAux",  "Crow_education_Winston"),  #  8,659 sqm -> IEEE 33 Zone 3 & HeatNet H6
]

# IEEE 33 nominal zone active loads [kW] from ieee33_data.m (sum = 3715 kW)
IEEE33_ZONE_P0_KW = [1415.0, 1380.0, 920.0]


def load_day_meters(csv_path: Path, bids: list[str], timestamps: list[str]) -> dict[str, dict[str, float]]:
    ts_set = set(timestamps)
    out = {}
    with csv_path.open("r", encoding="utf-8-sig", newline="") as f:
        hdr = f.readline().rstrip("\r\n").split(",")
        ti = hdr.index("timestamp")
        col_idx = {b: hdr.index(b) for b in bids}
        for line in f:
            parts = line.rstrip("\r\n").split(",")
            ts = parts[ti]
            if ts not in ts_set:
                continue
            row = {}
            for b, idx in col_idx.items():
                v = parts[idx].strip()
                if v and v.lower() != "nan":
                    row[b] = float(v)
            out[ts] = row
            if len(out) == len(ts_set):
                break
    return out


def load_day_weather(weather_path: Path, site: str, timestamps: list[str]) -> dict[str, float]:
    ts_set = set(timestamps)
    out = {}
    with weather_path.open("r", encoding="utf-8-sig", newline="") as f:
        for r in csv.DictReader(f):
            if r["site_id"] == site and r["timestamp"] in ts_set:
                val = r.get("airTemperature", "").strip()
                if val and val.lower() != "nan":
                    out[r["timestamp"]] = float(val)
    return out


def load_nasa_power(json_path: Path, date_str: str) -> tuple[list[float], list[float]]:
    with json_path.open("r", encoding="utf-8") as f:
        obj = json.load(f)
    params = obj["properties"]["parameter"]
    g_map = params["ALLSKY_SFC_SW_DWN"]
    t_map = params["T2M"]

    ymd = date_str.replace("-", "")
    g_24, t_24 = [], []
    for h in range(24):
        key = f"{ymd}{h:02d}"
        if key not in g_map or key not in t_map:
            raise KeyError(f"Missing NASA POWER timestamp {key} in {json_path.name}")
        gv = float(g_map[key])
        tv = float(t_map[key])
        if gv < -900 or tv < -900:
            raise ValueError(f"NASA POWER fill value detected at {key}")
        g_24.append(max(gv, 0.0))
        t_24.append(tv)
    return g_24, t_24


def main():
    proj_root = Path(__file__).resolve().parent.parent
    raw_dir = proj_root / "data" / "raw"
    out_dir = proj_root / "data"

    bids = [b for _, b in BUILDINGS]
    dt0 = datetime.strptime(TARGET_DATE, "%Y-%m-%d")
    ts_24 = [(dt0 + timedelta(hours=h)).strftime("%Y-%m-%d %H:%M:%S") for h in range(24)]
    ts_next0 = (dt0 + timedelta(hours=24)).strftime("%Y-%m-%d %H:%M:%S")
    ts_all = ts_24 + [ts_next0]

    print(f"Extracting {TARGET_SITE} data for {TARGET_DATE} (+ 24:00 closure)...")
    elec = load_day_meters(raw_dir / "electricity_cleaned.csv", bids, ts_all)
    hw = load_day_meters(raw_dir / "hotwater_cleaned.csv", bids, ts_all)
    w_temp = load_day_weather(raw_dir / "weather.csv", TARGET_SITE, ts_all)
    g_24, t_nasa_24 = load_nasa_power(raw_dir / "nasa_power_crow_201603.json", TARGET_DATE)

    # Verify all 24 hours are complete
    for ts in ts_24:
        for b in bids:
            if b not in elec.get(ts, {}) or b not in hw.get(ts, {}):
                raise RuntimeError(f"Missing meter reading for {b} at {ts}")
        if ts not in w_temp:
            raise RuntimeError(f"Missing BDG2 weather temperature at {ts}")

    # Build 25-point arrays (00:00..23:00 + 24:00 closure for 0..86400 s lookup interpolation)
    use_next = (
        ts_next0 in w_temp
        and all(b in elec.get(ts_next0, {}) for b in bids)
        and all(b in hw.get(ts_next0, {}) for b in bids)
    )
    ts_25 = ts_24 + ([ts_next0] if use_next else [ts_24[0]])
    g_25 = g_24 + [0.0]  # midnight irradiance = 0 W/m^2
    t_nasa_25 = t_nasa_24 + [t_nasa_24[0]]

    P_raw = [[elec[ts][b] for ts in ts_25] for b in bids]
    Q_raw = [[hw[ts][b] for ts in ts_25] for b in bids]
    T_amb_C = [w_temp[ts] for ts in ts_25]
    T_amb_K = [t + 273.15 for t in T_amb_C]

    # 1. Per-zone normalized electric profiles (each zone peaks at 1.0 * its IEEE 33 nominal P0)
    P_raw_zone_peaks = [max(P_raw[i][:24]) for i in range(3)]
    kE = [[P_raw[i][h] / P_raw_zone_peaks[i] for h in range(25)] for i in range(3)]

    P_ieee_tot = [
        sum(kE[i][h] * IEEE33_ZONE_P0_KW[i] for i in range(3))
        for h in range(25)
    ]
    P_raw_tot = [sum(P_raw[i][h] for i in range(3)) for h in range(25)]
    Q_raw_tot = [sum(Q_raw[i][h] for i in range(3)) for h in range(25)]

    P_raw_peak = max(P_raw_tot[:24])
    Q_raw_peak = max(Q_raw_tot[:24])
    HPR_real = Q_raw_peak / P_raw_peak

    # 2. Uniform thermal scaling factor so scaled system preserves EXACT real HPR & building shares
    P_ieee_peak = max(P_ieee_tot[:24])
    scale_ratio = P_ieee_peak / P_raw_peak
    Q_scaled = [[Q_raw[i][h] * scale_ratio for h in range(25)] for i in range(3)]
    Q_scaled_tot = [sum(Q_scaled[i][h] for i in range(3)) for h in range(25)]
    Q_design_nodes = [max(Q_scaled[i][:24]) for i in range(3)]
    kH = [[Q_scaled[i][h] / Q_design_nodes[i] for h in range(25)] for i in range(3)]

    # Cross-check BDG2 airTemperature vs NASA POWER T2M
    temp_mae = mean(abs(T_amb_C[h] - t_nasa_24[h]) for h in range(24))

    # 3. Write clean CSV
    csv_out = out_dir / "typical_day_24h.csv"
    fieldnames = [
        "hour", "t_sec",
        "kE1", "kE2", "kE3", "P_tot_kW",
        "kH1", "kH2", "kH3", "Q_H4_kW", "Q_H5_kW", "Q_H6_kW", "Q_tot_kW",
        "G_Wm2", "T_amb_C", "T_amb_K", "T_nasa_C",
        "P1_raw_kW", "P2_raw_kW", "P3_raw_kW", "Q1_raw_kW", "Q2_raw_kW", "Q3_raw_kW",
    ]
    with csv_out.open("w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        for h in range(25):
            writer.writerow({
                "hour": h,
                "t_sec": h * 3600,
                "kE1": round(kE[0][h], 6),
                "kE2": round(kE[1][h], 6),
                "kE3": round(kE[2][h], 6),
                "P_tot_kW": round(P_ieee_tot[h], 3),
                "kH1": round(kH[0][h], 6),
                "kH2": round(kH[1][h], 6),
                "kH3": round(kH[2][h], 6),
                "Q_H4_kW": round(Q_scaled[0][h], 3),
                "Q_H5_kW": round(Q_scaled[1][h], 3),
                "Q_H6_kW": round(Q_scaled[2][h], 3),
                "Q_tot_kW": round(Q_scaled_tot[h], 3),
                "G_Wm2": round(g_25[h], 3),
                "T_amb_C": round(T_amb_C[h], 3),
                "T_amb_K": round(T_amb_K[h], 3),
                "T_nasa_C": round(t_nasa_25[h], 3),
                "P1_raw_kW": round(P_raw[0][h], 3),
                "P2_raw_kW": round(P_raw[1][h], 3),
                "P3_raw_kW": round(P_raw[2][h], 3),
                "Q1_raw_kW": round(Q_raw[0][h], 3),
                "Q2_raw_kW": round(Q_raw[1][h], 3),
                "Q3_raw_kW": round(Q_raw[2][h], 3),
            })

    # 4. Write metadata JSON
    meta = {
        "site": TARGET_SITE,
        "lat": 45.388,
        "lng": -75.696,
        "date": TARGET_DATE,
        "buildings": [{"zone": z, "building_id": b} for z, b in BUILDINGS],
        "closure_used_next_day_00h": use_next,
        "raw_stats": {
            "P_peak_kW": round(P_raw_peak, 2),
            "Q_peak_kW": round(Q_raw_peak, 2),
            "HPR_real": round(HPR_real, 4),
            "P_zone_peaks_kW": [round(x, 2) for x in P_raw_zone_peaks],
            "Q_zone_peaks_kW": [round(max(Q_raw[i][:24]), 2) for i in range(3)],
        },
        "scaled_ieee33_stats": {
            "IEEE33_nominal_P_kW": sum(IEEE33_ZONE_P0_KW),
            "P_tot_peak_kW": round(P_ieee_peak, 2),
            "P_tot_min_kW": round(min(P_ieee_tot[:24]), 2),
            "scale_ratio": round(scale_ratio, 4),
            "Q_tot_peak_kW": round(max(Q_scaled_tot[:24]), 2),
            "Q_tot_min_kW": round(min(Q_scaled_tot[:24]), 2),
            "Q_design_H4_H5_H6_kW": [round(x, 2) for x in Q_design_nodes],
            "Q_shares_H4_H5_H6": [round(x / sum(Q_design_nodes), 4) for x in Q_design_nodes],
            "HPR_scaled": round(max(Q_scaled_tot[:24]) / P_ieee_peak, 4),
        },
        "weather_stats": {
            "G_peak_Wm2": round(max(g_24), 2),
            "T_amb_min_C": round(min(T_amb_C[:24]), 2),
            "T_amb_mean_C": round(mean(T_amb_C[:24]), 2),
            "T_amb_max_C": round(max(T_amb_C[:24]), 2),
            "BDG2_vs_NASA_T2M_MAE_C": round(temp_mae, 2),
        },
    }
    json_out = out_dir / "typical_day_24h_meta.json"
    with json_out.open("w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2, ensure_ascii=False)

    # 5. Optionally export .mat directly if scipy is available
    mat_saved = False
    try:
        import numpy as np
        from scipy.io import savemat

        mat_out = out_dir / "typical_day_24h.mat"
        savemat(
            mat_out,
            {
                "t_sec": np.arange(25, dtype=float) * 3600.0,
                "kE": np.array(kE, dtype=float).T,            # 25 x 3
                "kH": np.array(kH, dtype=float).T,            # 25 x 3
                "P_tot_W": np.array(P_ieee_tot, dtype=float) * 1e3,
                "Q_nodes_W": np.array(Q_scaled, dtype=float).T * 1e3,  # 25 x 3 (H4, H5, H6)
                "Q_tot_W": np.array(Q_scaled_tot, dtype=float) * 1e3,
                "G_Wm2": np.array(g_25, dtype=float),
                "T_amb_K": np.array(T_amb_K, dtype=float),
                "HPR_real": float(HPR_real),
                "scale_ratio": float(scale_ratio),
                "Q_design_nodes_W": np.array(Q_design_nodes, dtype=float) * 1e3,
            },
        )
        mat_saved = True
    except ImportError:
        pass

    # Print clear engineering summary
    print("\n=== Typical Day Packaging Summary ===")
    print(f"Site / Date         : {TARGET_SITE} (45.388N, 75.696W) | {TARGET_DATE}")
    print(f"Raw 3-bldg peaks    : P_peak = {P_raw_peak:.1f} kW, Q_peak = {Q_raw_peak:.1f} kW, HPR = {HPR_real:.4f}")
    print(f"Scaled IEEE33 peaks : P_peak = {P_ieee_peak:.1f} kW (min {min(P_ieee_tot[:24]):.1f} kW), scale = {scale_ratio:.4f}x")
    print(f"Scaled Heat peaks   : Q_peak = {max(Q_scaled_tot[:24]):.1f} kW (min {min(Q_scaled_tot[:24]):.1f} kW)")
    print(
        f"HeatNet ends H4/5/6 : {Q_design_nodes[0]:.1f} / {Q_design_nodes[1]:.1f} / {Q_design_nodes[2]:.1f} kW "
        f"(shares {100*Q_design_nodes[0]/sum(Q_design_nodes):.1f}% / "
        f"{100*Q_design_nodes[1]/sum(Q_design_nodes):.1f}% / "
        f"{100*Q_design_nodes[2]/sum(Q_design_nodes):.1f}%)"
    )
    print(f"Solar irradiance    : G_peak = {max(g_24):.2f} W/m^2")
    print(f"Ambient temperature : {min(T_amb_C[:24]):.1f} .. {max(T_amb_C[:24]):.1f} C (mean {mean(T_amb_C[:24]):.1f} C, BDG2 vs NASA MAE = {temp_mae:.2f} C)")
    print(f"\nSaved CSV  : {csv_out}")
    print(f"Saved JSON : {json_out}")
    if mat_saved:
        print(f"Saved MAT  : {out_dir / 'typical_day_24h.mat'}")
    else:
        print("Note: scipy not installed -> CSV saved cleanly; in MATLAB run readtable('data/typical_day_24h.csv') to convert to .mat.")


if __name__ == "__main__":
    main()
