#!/usr/bin/env python3

import csv
from collections import Counter, defaultdict
from pathlib import Path
from statistics import median


def main():
    proj_root = Path(__file__).resolve().parent.parent
    meta_file = proj_root / "data" / "raw" / "metadata.csv"
    if not meta_file.is_file():
        raise FileNotFoundError(f"metadata.csv not found at: {meta_file}")

    with meta_file.open("r", encoding="utf-8-sig", newline="") as f:
        rows = list(csv.DictReader(f))

    all_sites = {r["site_id"] for r in rows}
    print(f"Total buildings in BDG2 metadata: {len(rows)} (across {len(all_sites)} sites)\n")

    solar_by_site = Counter(
        r["site_id"] for r in rows if r.get("solar", "").strip().lower() == "yes"
    )

    cand = [
        r for r in rows
        if r.get("electricity", "").strip().lower() == "yes"
        and r.get("hotwater", "").strip().lower() == "yes"
    ]
    print(f"Buildings with BOTH electricity & hotwater: {len(cand)}\n")

    by_site = defaultdict(list)
    for r in cand:
        by_site[r["site_id"]].append(r)

    header = (
        f"{'site_id':<12} | {'Count':>5} | {'Solar':>5} | {'timezone':<18} | "
        f"{'lat':>8} | {'lng':>9} | Space usage breakdown"
    )
    print(header)
    print("-" * 108)

    sorted_sites = sorted(by_site.items(), key=lambda kv: len(kv[1]), reverse=True)
    for site, srows in sorted_sites:
        lats = [float(r["lat"]) for r in srows if r.get("lat")]
        lngs = [float(r["lng"]) for r in srows if r.get("lng")]
        lat_val = f"{median(lats):8.3f}" if lats else "     N/A"
        lng_val = f"{median(lngs):9.3f}" if lngs else "      N/A"
        tz = next((r["timezone"] for r in srows if r.get("timezone")), "N/A")
        usage_counts = Counter(r.get("primaryspaceusage", "Unknown") for r in srows)
        u_str = ", ".join(f"{u}({c})" for u, c in usage_counts.most_common())
        print(
            f"{site:<12} | {len(srows):>5} | {solar_by_site[site]:>5} | "
            f"{tz:<18} | {lat_val} | {lng_val} | {u_str}"
        )

    print("\n=== Detailed Candidate Buildings (Sites with >= 5 elec+hotwater buildings) ===")
    for site, srows in sorted_sites:
        if len(srows) < 5:
            continue
        lats = [float(r["lat"]) for r in srows if r.get("lat")]
        lngs = [float(r["lng"]) for r in srows if r.get("lng")]
        lat_str = f"{median(lats):.3f}" if lats else "N/A"
        lng_str = f"{median(lngs):.3f}" if lngs else "N/A"
        tz = next((r["timezone"] for r in srows if r.get("timezone")), "N/A")
        print(f"\n--- Site: {site} ({len(srows)} buildings, lat={lat_str}, lng={lng_str}, tz={tz}) ---")

        by_usage = defaultdict(list)
        for r in srows:
            by_usage[r.get("primaryspaceusage", "Unknown")].append(r)

        for usage, urows in sorted(by_usage.items(), key=lambda kv: len(kv[1]), reverse=True):
            urows.sort(key=lambda r: float(r["sqm"]) if r.get("sqm") else -1.0, reverse=True)
            for r in urows[:5]:
                sqm = f"{float(r['sqm']):8.0f}" if r.get("sqm") else "     N/A"
                print(
                    f"  {r['building_id']:<30} | {usage:<20} | "
                    f"{r.get('sub_primaryspaceusage', ''):<22} | {sqm} sqm | "
                    f"heat={r.get('heatingtype', '')}"
                )


if __name__ == "__main__":
    main()
