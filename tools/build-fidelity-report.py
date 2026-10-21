"""Reproducible analysis of saved observations; never refreshes a remote source."""
import collections
import datetime as dt
import hashlib
import json
import math
from pathlib import Path
import statistics as stats

ROOT = Path(__file__).resolve().parents[1]
OBS = ROOT / "docs/validation/observations"
OUT = ROOT / "docs/validation"


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def envelope(radius_m):
    # fields.gd: centered vacuum dipole plus a 5 nT IMF, satellite disabled.
    equator_nt = 30000.0 * (6371000.0 / radius_m) ** 3
    return equator_nt - 5.0, 2.0 * equator_nt + 5.0


def run():
    source_path = OBS / "goes-primary-magnetometers-7-day.json"
    raw = read(source_path)
    provenance = read(source_path.with_suffix(".provenance.json"))
    assert digest(source_path) == provenance["sha256"]
    valid, rejected, seen = [], collections.Counter(), set()
    low, high = envelope(42164000.0)
    for row in sorted(raw, key=lambda x: x["time_tag"]):
        if row.get("arcjet_flag") is not False:
            rejected["arcjet_or_unknown_flag"] += 1
            continue
        if row.get("satellite") != 19:
            rejected["different_satellite"] += 1
            continue
        if any(not isinstance(row.get(k), (int, float)) or not math.isfinite(row[k])
               for k in ("total", "Hp", "He", "Hn")) or row["total"] <= 0:
            rejected["invalid_field"] += 1
            continue
        assert row["time_tag"] not in seen, "Duplicate observation time"
        seen.add(row["time_tag"])
        # A distance to the entire possible model envelope, NOT a pointwise error.
        gap = max(low - row["total"], row["total"] - high, 0.0)
        valid.append({**row, "model_min_nt": low, "model_max_nt": high,
                      "envelope_gap_nt": gap, "envelope_gap_percent": 100 * gap / row["total"],
                      "outside_model_envelope": gap > 0})
    values = [r["total"] for r in valid]
    gaps = [r["envelope_gap_nt"] for r in valid]
    assert len(valid) + sum(rejected.values()) == len(raw)
    sensitivity = []
    for tolerance in (0.0, 0.01):
        conservative_low = envelope(42164000.0 * (1 + tolerance))[0]
        conservative_high = envelope(42164000.0 * (1 - tolerance))[1]
        outside = sum(not conservative_low <= b <= conservative_high for b in values)
        sensitivity.append({"radius_tolerance_percent": tolerance * 100,
                            "low_nt": conservative_low, "high_nt": conservative_high,
                            "outside": outside, "valid": len(valid),
                            "outside_percent": outside / len(valid) * 100})
    hours = collections.defaultdict(list)
    for row in valid:
        hours[row["time_tag"][:13] + ":00:00Z"].append(row)
    hourly = [{"time": t, "goes_median_nt": stats.median(r["total"] for r in group),
               "goes_min_nt": min(r["total"] for r in group),
               "goes_max_nt": max(r["total"] for r in group),
               "model_min_nt": low, "model_max_nt": high, "sample_count": len(group)}
              for t, group in sorted(hours.items())]
    boundary_path = OUT / "observational-comparison.json"
    boundary = read(boundary_path)
    br = boundary["rows"]
    differences = [r["app_pressure_balance_rp"] - r["shue98_empirical_r0_rp"] for r in br]
    bp = [r["app_minus_reference_pct"] for r in br]
    summary = {
        "goes": {"raw_records": len(raw), "valid_records": len(valid), "excluded": dict(rejected),
                 "first_utc": valid[0]["time_tag"], "last_utc": valid[-1]["time_tag"],
                 "min_nt": min(values), "max_nt": max(values), "median_nt": stats.median(values),
                 "model_min_nt": low, "model_max_nt": high,
                 "outside_count": sum(g > 0 for g in gaps),
                 "outside_percent": 100 * sum(g > 0 for g in gaps) / len(gaps),
                 "mean_envelope_gap_nt": stats.mean(gaps), "max_envelope_gap_nt": max(gaps),
                 "sensitivity": sensitivity},
        "boundary": {"count": len(br), "first_utc": boundary["first_time"],
                     "last_utc": boundary["last_time"], "signed_mean_difference_rp": stats.mean(differences),
                     "mae_rp": stats.mean(abs(x) for x in differences),
                     "rmse_rp": math.sqrt(stats.mean(x*x for x in differences)),
                     "median_abs_difference_percent": stats.median(abs(x) for x in bp),
                     "min_abs_difference_percent": min(abs(x) for x in bp),
                     "max_abs_difference_percent": max(abs(x) for x in bp),
                     "app_median_rp": stats.median(r["app_pressure_balance_rp"] for r in br),
                     "shue_median_rp": stats.median(r["shue98_empirical_r0_rp"] for r in br)},
        "interpretation": "GOES comparison is an unmatched-forcing, nominal-radius envelope exclusion, not colocated forecast skill. Shue comparison is model-to-model, not direct measured boundary error.",
        "source_hashes": {str(p.relative_to(ROOT)): digest(p) for p in
                          [source_path, boundary_path, ROOT/"scripts/physics/fields.gd", ROOT/"scripts/model/config.gd"]},
        "source_url": provenance["source_url"], "retrieved_at_utc": provenance["retrieved_at_utc"],
        "model_config": {"planet_b_t": 30e-6, "radius_m": 6371000, "sample_radius_m": 42164000,
                         "imf_t": 5e-9, "satellite_enabled": False,
                         "geometry": "all possible directions; centered vacuum dipole"},
    }
    (OUT / "fidelity-audit-20261017.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    shared_source = {"label": "NOAA SWPC GOES-19 |B| / 기본 지구 모형 범위 검사",
        "url": provenance["source_url"], "provider": "NOAA SWPC", "classification": "observation and model envelope",
        "filters": [f"UTC {valid[0]['time_tag']} – {valid[-1]['time_tag']}", "satellite = 19", "arcjet_flag = false", "finite Hp, He, Hn, total > 0", "no filling, interpolation or deduplication"],
        "caveats": [summary["interpretation"], "Real-time provisional data; false arcjet flag is not a research-grade calibration certificate.", "No measured satellite trajectory or event-matched upstream forcing is used."],
        "evidenceFlow": [{"title": "Saved official JSON", "detail": f"GET {provenance['source_url']}; retrieved {provenance['retrieved_at_utc']}; SHA256 {provenance['sha256']}"},
                         {"title": "Reproduce", "detail": "tools/build-fidelity-report.py reads cached JSON, applies quality filters, computes dipole envelope, hourly medians and radius sensitivity; no remote refresh."}],
        "metricDefinitions": [{"label": "범위 이탈 비율", "definition": "Number of quality-filtered one-minute total-field observations outside [30,000*(Rp/r)^3-5, 60,000*(Rp/r)^3+5] nT / valid minute observations. Satellite artificial field disabled; r=42,164 km. This is not accuracy or RMSE.",
                               "componentIds": ["report-summary", "goes-findings", "goes-trend", "goes-sensitivity", "report-methods"]}]}
    boundary_source = {"label": "저장된 NOAA 태양풍 55점 + Shue (1998) 경험 경계",
        "url": "https://agupubs.onlinelibrary.wiley.com/doi/abs/10.1029/98ja01103",
        "filters": [f"UTC {boundary['first_time']} – {boundary['last_time']}", "55 valid saved records"],
        "caveats": ["Shue is an empirical model, not observed crossing truth. Proton-only dynamic pressure; Te=Ti assumption."],
        "evidenceFlow": [{"title": "Prior successful calculation reused", "detail": "docs/validation/observational-comparison.json; tests/observational_comparison.gd; raw NOAA propagated upstream snapshot in docs/validation/observations. No engine suite rerun."}],
        "metricDefinitions": [{"label": "경계 반경 차이", "definition": "100*(app pressure-balance radius - Shue subsolar r0)/Shue r0. MAE and RMSE computed across 55 saved timestamp pairs in Rp.", "componentIds": ["report-summary", "boundary-findings", "boundary-trend", "report-methods"]}]}
    query = lambda rows, source, method: {"rows": rows, "source": source, "methods": [{"language": "Python", "code": method}]}
    snapshot = {"title": "현재 지구 모형은 관측 자기장의 변화 범위를 충분히 재현하지 못합니다",
        "surface": "report", "status": "reviewed", "generatedAt": provenance["retrieved_at_utc"], "filters": [],
        "audit": summary,
        "queries": {
            "goes_minutes": query(valid, shared_source, "Cached JSON -> quality filter -> model envelope and point-to-interval distance; see tools/build-fidelity-report.py."),
            "goes_hourly": query(hourly, shared_source, "Group valid GOES minutes by UTC calendar hour, median/min/max total nT. Incomplete first/last hours retained with sample_count; no time weighting."),
            "goes_sensitivity": query(sensitivity, shared_source, "For declared radius tolerance e, use lower at r*(1+e), upper at r*(1-e); count outside among the same valid minutes. e is an analyst sensitivity, not measured orbit uncertainty."),
            "boundary": query(br, boundary_source, "Read previously successful observational-comparison.json; signed difference, MAE, RMSE, median absolute percentage across 55 rows."),
        }}
    reports = ROOT / "reports"
    reports.mkdir(exist_ok=True)
    (reports / "fidelity-reviewed.json").write_text(json.dumps(snapshot, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    run()
