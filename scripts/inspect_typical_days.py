#!/usr/bin/env python3
"""Step 3: Inspect BDG2 Robin & Fox electricity/hotwater/weather data to pick
the cleanest 3 buildings (different uses) and best heating-season typical day.
Uses only Python standard library for zero-dependency execution.
"""

import csv
from collections import defaultdict
from datetime import datetime
from pathlib import Path
from statistics import mean, stdev


def load_selected_columns(csv_path: Path, target_cols: list[str]) -> dict[str, dict[str, float]]:
    """Fast column-sliced reader: returns {timestamp: {col: float}} (only valid floats)."""
    with csv_path.open("r", encoding="utf-8-sig", newline="") as f:
        header = f.readline().rstrip("\r\n").split(",")
        col_idx = {name: i for i, name in enumerate(header)}
        ts_idx = col_idx["timestamp"]
        present = [(c, col_idx[c]) for c in target_cols if c in col_idx]
        data = {}
        for line in f:
            parts = line.rstrip("\r\n").split(",")
            if len(parts) <= ts_idx:
                continue
            ts = parts[ts_idx]
            row = {}
            for name, idx in present:
                if idx < len(parts):
                    val = parts[idx].strip()
                    if val and val.lower() != "nan":
                        try:
                            row[name] = float(val)
                        except ValueError:
                            pass
            data[ts] = row
    return data


def load_weather(weather_path: Path, target_sites: set[str]) -> dict[str, dict[str, tuple[float | None, float | None]]]:
    """Returns {site_id: {timestamp: (airTemp_C, cloudCoverage)}}."""
    out = defaultdict(dict)
    with weather_path.open("r", encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        for r in reader:
            s = r.get("site_id", "")
            if s not in target_sites:
                continue
            ts = r["timestamp"]
            t_str = r.get("airTemperature", "").strip()
            c_str = r.get("cloudCoverage", "").strip()
            temp = float(t_str) if t_str and t_str.lower() != "nan" else None
            cloud = float(c_str) if c_str and c_str.lower() != "nan" else None
            out[s][ts] = (temp, cloud)
    return out


def analyze_site(
    site_name: str,
    bldg_meta: list[dict],
    elec_data: dict[str, dict[str, float]],
    hw_data: dict[str, dict[str, float]],
    weather_site: dict[str, tuple[float | None, float | None]],
    preferred_months: set[int],
):
    print("=" * 105)
    print(f"SITE: {site_name}  (Candidate buildings with elec+hotwater in metadata: {len(bldg_meta)})")
    print("=" * 105)

    # 1. Check data completeness per building during heating months (Nov-Mar)
    heating_ts = [
        ts for ts in elec_data
        if int(ts[5:7]) in {1, 2, 3, 11, 12}
    ]
    n_tot = len(heating_ts)
    print(f"\n[1] Building meter completeness during Nov-Mar ({n_tot} hourly stamps):")
    print(f"  {'building_id':<28} | {'usage':<20} | {'sub_usage':<18} | {'sqm':>6} | {'elec%':>6} | {'hw%':>6} | {'P_med':>7} | {'Q_med':>7}")
    print("  " + "-" * 100)

    scored = []
    for m in bldg_meta:
        bid = m["building_id"]
        e_vals = [elec_data[ts][bid] for ts in heating_ts if bid in elec_data[ts] and elec_data[ts][bid] > 0]
        h_vals = [hw_data[ts][bid] for ts in heating_ts if ts in hw_data and bid in hw_data[ts] and hw_data[ts][bid] > 0]
        e_pct = 100.0 * len(e_vals) / max(n_tot, 1)
        h_pct = 100.0 * len(h_vals) / max(n_tot, 1)
        p_med = sorted(e_vals)[len(e_vals) // 2] if e_vals else 0.0
        q_med = sorted(h_vals)[len(h_vals) // 2] if h_vals else 0.0
        sqm = float(m["sqm"]) if m.get("sqm") else 0.0
        scored.append((m, e_pct, h_pct, p_med, q_med, sqm))

    # Sort by min(elec%, hw%) desc, then sqm desc
    scored.sort(key=lambda x: (min(x[1], x[2]) >= 80, min(x[1], x[2]), x[5]), reverse=True)
    for m, e_pct, h_pct, p_med, q_med, sqm in scored[:15]:
        print(
            f"  {m['building_id']:<28} | {m['primaryspaceusage']:<20} | "
            f"{m['sub_primaryspaceusage']:<18} | {sqm:6.0f} | {e_pct:5.1f}% | {h_pct:5.1f}% | "
            f"{p_med:7.1f} | {q_med:7.1f}"
        )

    # 2. Auto-select 3 buildings with distinct sub_primaryspaceusage (or primaryspaceusage) and high completeness
    chosen = []
    used_types = set()
    for m, e_pct, h_pct, p_med, q_med, sqm in scored:
        if min(e_pct, h_pct) < 50 or p_med <= 1.0 or q_med <= 1.0:
            continue
        key = m["sub_primaryspaceusage"] or m["primaryspaceusage"]
        if key not in used_types:
            chosen.append(m)
            used_types.add(key)
        if len(chosen) == 3:
            break

    if len(chosen) < 3:
        print(f"\n[!] Could not find 3 distinct high-completeness buildings for {site_name}.")
        return

    bids = [m["building_id"] for m in chosen]
    print("\n[2] Auto-selected 3 distinct-function buildings:")
    for i, m in enumerate(chosen, 1):
        print(
            f"  Zone {i}: {m['building_id']} "
            f"({m['primaryspaceusage']} / {m['sub_primaryspaceusage']}, {float(m['sqm']):.0f} sqm)"
        )

    # 3. Group timestamps by calendar day and filter clean weekdays in preferred months
    by_day = defaultdict(list)
    for ts in elec_data:
        by_day[ts[:10]].append(ts)

    candidates = []
    for day, ts_list in sorted(by_day.items()):
        if len(ts_list) != 24:
            continue
        dt = datetime.strptime(day, "%Y-%m-%d")
        if dt.month not in preferred_months or dt.weekday() >= 5:
            continue  # weekdays only
        ts_list.sort()

        ok = True
        p_series = [[] for _ in range(3)]
        q_series = [[] for _ in range(3)]
        temps = []
        clouds = []

        for ts in ts_list:
            w = weather_site.get(ts)
            if w is None or w[0] is None:
                ok = False
                break
            temps.append(w[0])
            if w[1] is not None:
                clouds.append(w[1])

            erow = elec_data.get(ts, {})
            hrow = hw_data.get(ts, {})
            for i, b in enumerate(bids):
                if b not in erow or b not in hrow:
                    ok = False
                    break
                ev, hv = erow[b], hrow[b]
                if ev <= 0 or hv <= 0:
                    ok = False
                    break
                p_series[i].append(ev)
                q_series[i].append(hv)
            if not ok:
                break

        if not ok:
            continue
        # Ensure real variation (not frozen sensor)
        if any(stdev(s) < 1e-3 for s in p_series + q_series):
            continue

        p_tot = [sum(p_series[i][h] for i in range(3)) for h in range(24)]
        q_tot = [sum(q_series[i][h] for i in range(3)) for h in range(24)]
        p_peak = max(p_tot)
        q_peak = max(q_tot)
        hpr = q_peak / p_peak
        p_b_peaks = [max(s) for s in p_series]
        q_b_peaks = [max(s) for s in q_series]
        w_q = [x / sum(q_b_peaks) for x in q_b_peaks]
        t_mean = mean(temps)
        c_mean = mean(clouds) if clouds else -1.0

        # Score: prefer clear/partly cloudy (low cloud), reasonable heating temp, good HPR (0.35-1.2)
        score = (0.0 if c_mean < 0 else -c_mean) - abs(t_mean - 6.0) * 0.3
        candidates.append((score, day, dt.strftime("%a"), min(temps), t_mean, max(temps), c_mean, p_peak, q_peak, hpr, w_q))

    candidates.sort(key=lambda x: x[0], reverse=True)
    print(f"\n[3] Clean weekdays found in months {sorted(preferred_months)}: {len(candidates)}")
    if not candidates:
        return

    print(
        f"  {'Date':<10} {'Day':<3} | {'Tmin':>5} {'Tavg':>5} {'Tmax':>5} | {'Cloud':>5} | "
        f"{'P_peak':>7} {'Q_peak':>7} {'HPR':>5} | Heat peak shares (w1, w2, w3)"
    )
    print("  " + "-" * 96)
    for _, day, wd, tmin, tavg, tmax, cm, pp, qp, hpr, wq in candidates[:10]:
        c_str = f"{cm:5.1f}" if cm >= 0 else "  N/A"
        print(
            f"  {day:<10} {wd:<3} | {tmin:5.1f} {tavg:5.1f} {tmax:5.1f} | {c_str} | "
            f"{pp:7.1f} {qp:7.1f} {hpr:5.2f} | ({wq[0]:.3f}, {wq[1]:.3f}, {wq[2]:.3f})"
        )
    print()


def main():
    proj_root = Path(__file__).resolve().parent.parent
    raw_dir = proj_root / "data" / "raw"

    meta_path = raw_dir / "metadata.csv"
    elec_path = raw_dir / "electricity_cleaned.csv"
    hw_path = raw_dir / "hotwater_cleaned.csv"
    weather_path = raw_dir / "weather.csv"

    target_sites = {"Robin", "Fox"}
    by_site_meta = defaultdict(list)
    all_target_bids = []
    with meta_path.open("r", encoding="utf-8-sig", newline="") as f:
        for r in csv.DictReader(f):
            if (
                r["site_id"] in target_sites
                and r.get("electricity", "").strip().lower() == "yes"
                and r.get("hotwater", "").strip().lower() == "yes"
            ):
                by_site_meta[r["site_id"]].append(r)
                all_target_bids.append(r["building_id"])

    print(f"Loading {len(all_target_bids)} candidate buildings from electricity & hotwater CSVs...")
    elec_data = load_selected_columns(elec_path, all_target_bids)
    hw_data = load_selected_columns(hw_path, all_target_bids)
    weather = load_weather(weather_path, target_sites)
    print("Data loaded.\n")

    # Robin (London): Feb/Mar/Nov -> cool heating season + decent solar elevation
    analyze_site("Robin", by_site_meta["Robin"], elec_data, hw_data, weather["Robin"], {2, 3, 11})
    # Fox (Arizona): Jan/Feb/Dec -> coolest winter months with peak hot water demand
    analyze_site("Fox", by_site_meta["Fox"], elec_data, hw_data, weather["Fox"], {1, 2, 12})


if __name__ == "__main__":
    main()
