#!/usr/bin/env python3
"""Assemble finished, checksum-verified reference shards without inventing data.

The normal mode refuses an incomplete run. --partial writes distinctly named
partial artifacts, useful when the shared wall-clock deadline is reached.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import math
import os
import statistics
import subprocess
import uuid
from collections import defaultdict
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

PROJECT = Path(__file__).resolve().parents[2]
KST = timezone(timedelta(hours=9))
GROUP_FIELDS = (
    "geometry", "distance_m", "level", "field_model", "measurement_kind",
    "reconnection_entry", "shadow_pressure_enabled", "planet_field_enabled",
    "comparison", "omni_utc_s", "planet", "planet_radius_m", "distance_au",
)
DEFAULTS = {
    "field_model": "vacuum", "measurement_kind": "gate", "reconnection_entry": "off",
    "shadow_pressure_enabled": False, "planet_field_enabled": False,
    "comparison": False, "omni_utc_s": 0, "planet": "Earth",
    "planet_radius_m": 6371000.0, "distance_au": 1.0,
}
COLORS = ["65d2df", "8fabef", "e9b978", "f58f9b", "b3a0ef"]
T95 = {1: 12.706, 2: 4.303, 3: 3.182, 4: 2.776}


def read_json(path: Path) -> dict[str, Any]:
    with path.open("r", encoding="utf-8-sig") as stream:
        value = json.load(stream)
    if not isinstance(value, dict):
        raise ValueError(f"JSON object required: {path}")
    return value


def sha256(path: Path) -> str:
    result = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            result.update(block)
    return result.hexdigest()


def finite(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def group_key(row: dict[str, Any]) -> tuple[Any, ...]:
    return tuple(row.get(field, DEFAULTS.get(field)) for field in GROUP_FIELDS)


def verify_spec(spec: dict[str, Any], task: dict[str, Any], task_id: str) -> None:
    operational = {"checkpoint_base", "checkpoint_every", "export_base", "reference_priority_script_sha256"}
    expected = {key: value for key, value in task["spec"].items() if key not in operational}
    actual = {key: value for key, value in spec.items() if key not in operational}
    if actual.keys() != expected.keys():
        raise ValueError(f"계획과 실제 설정 항목 불일치: {task_id}")
    for key in expected:
        if actual[key] != expected[key]:
            raise ValueError(f"계획과 실제 설정 불일치: {task_id} / {key}")


def verify_and_load(snapshot: Path) -> dict[str, Any]:
    folder = snapshot / "docs" / "validation" / "shield-experiments"
    schedule_path = folder / "reference-schedule.json"
    schedule = read_json(schedule_path)
    launch = read_json(folder / "reference-launch.json")
    if sha256(schedule_path) != launch.get("schedule_sha256"):
        raise ValueError("실행 후 기준 계획 지문이 달라졌습니다.")
    matches = [entry for entry in schedule["options"] if int(entry["stage"]) == int(schedule["chosen_stage"])]
    if len(matches) != 1:
        raise ValueError("선택한 실행 단계가 모호합니다.")
    tasks: dict[str, dict[str, Any]] = {}
    for lane in matches[0]["assignment"]["lanes"]:
        for task in lane["tasks"]:
            if task["id"] in tasks:
                raise ValueError(f"중복 조건 묶음: {task['id']}")
            tasks[task["id"]] = task
    markers = folder / "reference-parts"
    completed = {}
    fingerprint = None
    marker_paths = []
    if markers.exists():
        marker_paths = sorted(markers.glob("done-*.json")) + sorted(markers.glob("priority-done-*.json"))
    for marker_path in marker_paths:
        marker = read_json(marker_path)
        task_id = marker.get("task_id")
        if task_id not in tasks or marker_path.name not in (f"done-{task_id}.json", f"priority-done-{task_id}.json"):
            raise ValueError(f"계획에 없는 결과: {marker_path}")
        task = tasks[task_id]
        result_path = Path(marker["result_json"]).resolve()
        if not result_path.is_relative_to(snapshot.resolve()) or not result_path.is_file():
            raise ValueError(f"실행 사본 밖이거나 없는 결과: {result_path}")
        if sha256(result_path) != marker.get("result_sha256"):
            raise ValueError(f"결과 지문 불일치: {result_path}")
        if marker.get("dataset") != task["dataset"]:
            raise ValueError(f"실험 분류 불일치: {task_id}")
        if fingerprint is None:
            fingerprint = marker.get("source_sha256")
        elif fingerprint != marker.get("source_sha256"):
            raise ValueError(f"조건 묶음의 코드 지문이 서로 다릅니다: {task_id}")
        payload = read_json(result_path)["shield_experiment"]
        spec = payload["spec"]
        verify_spec(spec, task, task_id)
        if marker_path.name.startswith("priority-done-"):
            helper_hash = marker.get("priority_script_sha256", "")
            if len(helper_hash) != 64 or spec.get("reference_priority_script_sha256") != helper_hash:
                raise ValueError(f"우선 작업 지문 불일치: {task_id}")
        cells = payload["cells"]
        if len(cells) != int(task["cells"]) or len(cells) != int(marker["completed"]) or int(marker["completed"]) != int(marker["total"]):
            raise ValueError(f"완료 칸 수 불일치: {task_id}")
        if len({int(cell["cell_index"]) for cell in cells}) != len(cells):
            raise ValueError(f"조건 묶음 내부 칸 인덱스 중복: {task_id}")
        # The original lane wins if both copies finished; both remain on disk.
        if task_id not in completed:
            completed[task_id] = {"task": task, "marker": marker, "payload": payload}
    missing = sorted(set(tasks) - set(completed))
    return {"snapshot": str(snapshot.resolve()), "schedule": schedule, "launch": launch, "tasks": tasks, "completed": completed, "partial": {},
            "missing": missing, "expected_cells": sum(int(task["cells"]) for task in tasks.values()),
            "completed_cells": sum(int(entry["marker"]["completed"]) for entry in completed.values()),
            "source_sha256": fingerprint}


def isolated_environment() -> dict[str, str]:
    environment = os.environ.copy()
    isolated = PROJECT / ".scratch/shield-experiments/test-env"
    for key, folder in (("APPDATA", "app"), ("LOCALAPPDATA", "local"), ("TEMP", "tmp"), ("TMP", "tmp")):
        target = isolated / folder
        target.mkdir(parents=True, exist_ok=True)
        environment[key] = str(target)
    return environment


def reextract_checkpoints(run: dict[str, Any]) -> dict[str, Any]:
    godot = Path(r"C:\Users\woolr\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe")
    script = PROJECT / ".scratch/shield-experiments/extract_reference_checkpoints.gd"
    output = PROJECT / ".scratch/shield-experiments/test-env/tmp" / f"verify-checkpoints-{uuid.uuid4().hex}.json"
    environment = isolated_environment()
    command = [str(godot), "--headless", "--path", run["snapshot"], "--script", str(script), "--", str(output)]
    flags = subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0
    result = subprocess.run(command, capture_output=True, text=True, encoding="utf-8", errors="replace", env=environment, timeout=120, creationflags=flags)
    if result.returncode != 0 or "SCRIPT ERROR" in result.stderr or "SCRIPT ERROR" in result.stdout:
        raise ValueError(f"체크포인트 재검증 실패 ({result.returncode}): {result.stdout}\n{result.stderr}")
    return read_json(output)


def include_checkpoints(run: dict[str, Any], path: Path, verifier: Any = None) -> None:
    saved = read_json(path)
    if saved.get("schema") != "shield-reference-partial-checkpoints/1" or saved.get("schedule_sha256") != run["launch"].get("schedule_sha256"):
        raise ValueError("체크포인트 추출 자료와 실행 계획이 일치하지 않습니다.")
    fresh = (verifier or reextract_checkpoints)(run)
    for key in ("schema", "source_sha256", "schedule_sha256", "cells", "tasks"):
        if saved.get(key) != fresh.get(key):
            raise ValueError("추출 자료가 현재 검증된 체크포인트와 다릅니다. 새로 추출하세요.")
    fingerprint = saved.get("source_sha256")
    if run["source_sha256"] is not None and fingerprint != run["source_sha256"]:
        raise ValueError("완료 결과와 체크포인트의 코드 지문이 다릅니다.")
    run["source_sha256"] = fingerprint
    snapshot = Path(run["snapshot"])
    partial = {}
    for task_id, entry in saved.get("tasks", {}).items():
        if task_id not in run["tasks"]:
            raise ValueError(f"계획에 없는 체크포인트: {task_id}")
        if task_id in run["completed"]:
            continue
        task = run["tasks"][task_id]
        checkpoint = Path(entry["checkpoint"]).resolve()
        if not checkpoint.is_relative_to(snapshot) or not checkpoint.is_file() or sha256(checkpoint) != entry.get("checkpoint_sha256"):
            raise ValueError(f"체크포인트 지문 불일치: {task_id}")
        payload = entry["payload"]
        verify_spec(payload["spec"], task, task_id)
        cells = payload["cells"]
        if entry.get("dataset") != task["dataset"] or int(entry["total"]) != int(task["cells"]) or len(cells) != int(entry["completed"]):
            raise ValueError(f"체크포인트 조건 또는 완료 수 불일치: {task_id}")
        indices = [int(cell["cell_index"]) for cell in cells]
        if len(set(indices)) != len(indices) or any(index < 0 or index >= int(entry["total"]) for index in indices):
            raise ValueError(f"체크포인트 칸 인덱스가 중복되거나 범위를 벗어났습니다: {task_id}")
        partial[task_id] = {"task": task, "checkpoint": {key: value for key, value in entry.items() if key != "payload"}, "payload": payload}
    run["partial"] = partial
    run["completed_cells"] += sum(len(entry["payload"]["cells"]) for entry in partial.values())


def summaries_by_dataset(run: dict[str, Any]) -> dict[str, dict[str, list[dict[str, Any]]]]:
    output: dict[str, dict[str, list[dict[str, Any]]]] = defaultdict(lambda: defaultdict(list))
    for is_partial, entries in ((False, run["completed"]), (True, run["partial"])):
        for task_id, entry in entries.items():
            dataset = entry["task"]["dataset"]
            payload = entry["payload"]
            for field in ("cells", "summary", "disk_summary", "surface_summary", "minimum_moments"):
                for item in payload.get(field, []):
                    output[dataset][field].append({**item, "reference_task_id": task_id, "reference_partial_group": is_partial})
    return output


def expected_moment_counts(run: dict[str, Any]) -> dict[tuple[Any, ...], int]:
    planned: dict[tuple[Any, ...], set[float]] = defaultdict(set)
    for task in run["tasks"].values():
        if task["dataset"] not in ("experiment2-earth", "experiment2-mars"):
            continue
        spec = task["spec"]
        base = spec["base"]
        models = ("vacuum", "confined") if spec.get("both_models", False) else (base["field_model"],)
        for model in models:
            row = {"geometry": spec["geometries"][0], "distance_m": spec["distances_m"][0],
                   "level": spec["levels"][0], "field_model": model,
                   "measurement_kind": base["measurement_kind"], "reconnection_entry": base["reconnection_entry"],
                   "shadow_pressure_enabled": base["shadow_pressure_enabled"], "planet_field_enabled": base["planet_field_enabled"],
                   "planet": base["planet"], "planet_radius_m": base["radius_m"], "distance_au": base["distance_au"]}
            planned[group_key(row)].update(spec["moments"])
    return {key: len(values) for key, values in planned.items()}


def minimum_moments(rows: list[dict[str, Any]], target: float, theories: dict[tuple[Any, ...], Any], expected_counts: dict[tuple[Any, ...], int] | None = None, metric_key: str = "") -> list[dict[str, Any]]:
    groups: dict[tuple[Any, ...], list[dict[str, Any]]] = defaultdict(list)
    for row in rows:
        groups[group_key(row)].append(row)
    for key in expected_counts or {}:
        groups.setdefault(key, [])
    result = []
    for key, points in sorted(groups.items(), key=lambda pair: str(pair[0])):
        if not points:
            planned = dict(zip(GROUP_FIELDS, key))
            expected = expected_counts[key] if expected_counts else 0
            result.append({"planet": planned["planet"], "distance_rp": planned["distance_m"] / planned["planet_radius_m"],
                           "level": planned["level"], "field_model": planned["field_model"], "metric": metric_key,
                           "target_pct": target, "min_moment_ci": None, "min_moment_mean": None,
                           "theory_required_moment": None, "ci_to_theory_ratio": None,
                           "valid_points": 0, "excluded_points": 0, "status": f"미착수 · N/A (0/{expected}점)"})
            continue
        points.sort(key=lambda row: row["moment"])
        ci_moment = None
        interpolated = None
        valid = 0
        excluded = 0
        mean_reached = False
        for index, row in enumerate(points):
            eligible = (row.get("eligible_minimum", False) and not row.get("preview", True)
                        and int(row.get("seeds", 0)) >= int(row.get("expected_seeds", 1))
                        and int(row.get("excluded_numerical_cells", 0)) == 0
                        and int(row.get("error_cells", 0)) == 0)
            if not eligible:
                excluded += 1
                continue
            mean = row.get("mean_pct")
            low = row.get("ci_low_pct")
            if finite(mean):
                valid += 1
                mean_reached = mean_reached or mean >= target
            if ci_moment is None and finite(low) and low >= target:
                ci_moment = row["moment"]
            if interpolated is None and finite(mean) and mean >= target:
                if index == 0:
                    interpolated = row["moment"]
                else:
                    previous = points[index - 1]
                    prev = previous.get("mean_pct")
                    if previous.get("eligible_minimum", False) and finite(prev):
                        fraction = max(0.0, min(1.0, (target - prev) / max(mean - prev, 1e-12)))
                        interpolated = math.exp(math.log(previous["moment"]) * (1 - fraction) + math.log(row["moment"]) * fraction)
        status = "도달" if ci_moment is not None else ("평균만 도달 · 불확실" if interpolated is not None else "시험 범위에서 미도달")
        if mean_reached and ci_moment is None and interpolated is None:
            status = "평균만 도달 · 보간 불가"
        if valid == 0:
            status = "기준 통과 없음 · N/A"
        if excluded:
            status += f" · {excluded}점 제외(수치/표본/미리보기)"
        expected = (expected_counts or {}).get(key, len(points))
        if len(points) < expected:
            ci_moment = None
            interpolated = None
            status = f"계획한 모멘트 미완료 · N/A ({len(points)}/{expected}점)"
        first = points[0]
        theory = theories.get(key)
        ratio = ci_moment / theory if finite(ci_moment) and finite(theory) and theory > 0 else None
        result.append({"planet": first["planet"], "distance_rp": first["distance_m"] / first["planet_radius_m"],
                       "level": first["level"], "field_model": first["field_model"], "metric": first["metric_key"],
                       "target_pct": target, "min_moment_ci": ci_moment, "min_moment_mean": interpolated,
                       "theory_required_moment": theory, "ci_to_theory_ratio": ratio,
                       "valid_points": valid, "excluded_points": excluded, "status": status})
    return result


def mean_ci(values: list[Any]) -> tuple[Any, Any, Any]:
    if not values or not all(finite(value) for value in values):
        return None, None, None
    mean = statistics.fmean(values)
    if len(values) < 2:
        return mean, None, None
    critical = T95.get(len(values) - 1)
    if critical is None:
        raise ValueError("요청된 seed 수에 맞는 t 계수가 없습니다.")
    half = critical * statistics.stdev(values) / math.sqrt(len(values))
    return mean, mean - half, mean + half


def earth_groups(cells: list[dict[str, Any]]) -> list[dict[str, Any]]:
    groups: dict[tuple[Any, ...], list[dict[str, Any]]] = defaultdict(list)
    for row in cells:
        groups[group_key(row) + (row["moment"],)].append(row)
    result = []
    for _, rows in sorted(groups.items(), key=lambda pair: str(pair[0])):
        first = rows[0]
        expected = int(first.get("expected_seeds", 1))
        reliable = [row for row in rows if "error" not in row and row.get("numerically_reliable", False) and row.get("shadow_converged", False)]
        full = len(rows) == expected and len(reliable) == expected and not any(row.get("preview", True) for row in rows)
        item = {"planet": first["planet"], "distance_rp": first["distance_m"] / first["planet_radius_m"],
                "level": first["level"], "moment": first["moment"], "omni_utc_s": first.get("omni_utc_s", 0),
                "shue_rp": first.get("shue_rp"), "seeds_valid": len(reliable), "seeds_expected": expected,
                "quantitative": full, "errors": sum("error" in row for row in rows)}
        for field in ("off_standoff_m", "on_standoff_m", "eta_particle_pct", "eta_energy_pct", "eta_entry_pct", "eta_entry_weight_pct"):
            values = [row.get(field) for row in reliable] if full else []
            mean, low, high = mean_ci(values)
            if field.endswith("standoff_m"):
                radius = first["planet_radius_m"]
                mean, low, high = (x / radius if x is not None else None for x in (mean, low, high))
            item[field] = {"mean": mean, "low": low, "high": high}
        for field in ("off_geo_exposed", "on_geo_exposed"):
            values = [row.get(field) for row in reliable] if full else []
            item[field] = sum(value is True for value in values) if values and all(isinstance(value, bool) for value in values) else None
        result.append(item)
    return result


def display(value: Any, precision: int = 4) -> str:
    return f"{value:.{precision}g}" if finite(value) else "N/A"


def display_interval(value: dict[str, Any]) -> str:
    if not finite(value.get("mean")):
        return "N/A"
    if finite(value.get("low")) and finite(value.get("high")):
        return f"{display(value['mean'])} [{display(value['low'])}, {display(value['high'])}]"
    return display(value["mean"])


def condition_label(level: str) -> str:
    return {"Quiet": "조용함", "Severe": "강함", "Extreme": "극심함", "Storm2015": "2015-03-17"}.get(level, level)


def write_new(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("x", encoding="utf-8", newline="") as stream:
        stream.write(content)


def build_graphs(earth: list[dict[str, Any]], disk: list[dict[str, Any]], surface: list[dict[str, Any]]) -> dict[str, Any]:
    storm = [row for row in earth if row["level"] == "Storm2015" and row["omni_utc_s"]]
    graph = {"title": "2015-03-17 정상 상태별 지구 코 거리", "x_title": "2015-03-17 UTC · 시", "y_title": "지구 코 거리 · Rp",
             "log_x": False, "series": [], "references": [{"value": 6.6, "label": "정지궤도 6.6 Rp"}]}
    for moment in sorted({row["moment"] for row in storm}):
        for name, field in (("OFF", "off_standoff_m"), ("ON", "on_standoff_m")):
            points = []
            for row in sorted(storm, key=lambda item: item["omni_utc_s"]):
                value = row[field]
                if row["moment"] == moment and row["quantitative"] and finite(value["mean"]):
                    points.append({"x": (row["omni_utc_s"] % 86400) / 3600.0, "y": value["mean"], "lo": value["low"], "hi": value["high"]})
            if points:
                graph["series"].append({"name": f"{moment:.3g} A·m² {name}", "color": COLORS[len(graph["series"]) % len(COLORS)], "points": points})
    references = {row["omni_utc_s"]: row["shue_rp"] for row in storm if finite(row.get("shue_rp"))}
    if references:
        graph["series"].append({"name": "Shue 1998", "color": "d9dce7", "points": [{"x": (time % 86400) / 3600.0, "y": references[time]} for time in sorted(references)]})
    graphs = {"reference-storm": graph}
    for metric, rows in (("disk", disk), ("surface", surface)):
        for planet in ("Earth", "Mars"):
            chosen = [row for row in rows if row.get("planet") == planet and row.get("level") == "Quiet"
                      and abs(row["distance_m"] / row["planet_radius_m"] - 12.0) < 1e-8]
            points = []
            for row in sorted(chosen, key=lambda item: item["moment"]):
                if row.get("eligible_minimum", False) and not row.get("preview", True) and finite(row.get("mean_pct")):
                    point = {"x": row["moment"], "y": row["mean_pct"]}
                    if finite(row.get("ci_low_pct")) and finite(row.get("ci_high_pct")):
                        point.update(lo=row["ci_low_pct"], hi=row["ci_high_pct"])
                    points.append(point)
            name = f"reference-{planet.lower()}-12rp-quiet-{metric}"
            graphs[name] = {"title": f"{planet} · 12 Rp · 조용함 · {metric}", "x_title": "위성 모멘트 · A·m²",
                            "y_title": "감소율 η · % (95% 구간)", "log_x": True,
                            "series": [{"name": "가둔 모델 · 유효한 seed 4개", "color": COLORS[0], "points": points}] if points else [],
                            "references": [{"value": 50.0, "label": "50%"}, {"value": 90.0, "label": "90%"}]}
    return graphs


def render_documents(run: dict[str, Any], groups: dict[str, dict[str, list[dict[str, Any]]]], minima: list[dict[str, Any]], graphs: dict[str, Any], suffix: str = "") -> tuple[str, str]:
    completed = not run["missing"]
    state = "완료" if completed else ("시한 경과 후 중단 · 미완료" if run.get("stopped", False) else "중단 또는 실행 중 · 미완료")
    shared = (f"상태: **{state}**. 완료 {run['completed_cells']}/{run['expected_cells']}칸. "
              "seed 4개, 추적 입자 300개, 목표 OFF 통과 400개. 100 Rp·극심함과 실험 2 진공 모델은 시간 예산에 따라 제외했다. "
              "수치 신뢰 부족·미수렴·표본 부족은 정량 집계에서 제외한다. "
              "지정장 2D3V 시험 입자 모델이며 자체일관 MHD, 충격파 뒤 감속, 전리층 유도 자기권, 동적 재결합은 계산하지 않는다.\n")
    timestamps = [entry["marker"].get("recorded_at") for entry in run["completed"].values() if entry["marker"].get("recorded_at")]
    start = run["launch"].get("started_unix_s")
    if timestamps and finite(start):
        last = max(datetime.fromisoformat(value).replace(tzinfo=KST) for value in timestamps)
        elapsed = max(0.0, last.timestamp() - start)
        shared += f"\n시작부터 마지막 완료 묶음까지 벽시계 시간: {elapsed / 3600:.2f}시간 ({last.strftime('%Y-%m-%d %H:%M:%S')} 한국 시간).\n"
    if run.get("stopped", False):
        deadline = run["launch"].get("deadline_unix_s")
        if finite(deadline):
            shared += "\n공통 시한: " + datetime.fromtimestamp(deadline, KST).strftime("%Y-%m-%d %H:%M:%S") + " 한국 시간. "
        checkpoint_times = [read_json(Path(entry["checkpoint"]["checkpoint"])).get("saved_at") for entry in run["partial"].values()]
        checkpoint_times = [value for value in checkpoint_times if value]
        if checkpoint_times:
            shared += "마지막 중단 체크포인트 기록: " + max(checkpoint_times).replace("T", " ") + " 한국 시간. "
        shared += "시한과 중단 기록 사이의 차이는 원인을 확인하지 못했다.\n"
    shared += f"\n[원자료와 신뢰구간](validation/shield-experiments/reference-results{suffix}.json)\n"
    earth = earth_groups(groups.get("experiment1-main", {}).get("cells", []) + groups.get("experiment1-storm", {}).get("cells", []))
    doc1 = "# 실험 1 · 폭풍과 지구 자기장 및 위성\n\n" + shared
    doc1 += "\n각 시간은 독립 정상 상태다. 지구 경계 반응은 준정적 반복이고 재결합 유입은 정적 법선장 대용값이다.\n\n"
    doc1 += "| 조건 | 모멘트 A·m² | 유효 seed | 코 OFF→ON Rp | 정지궤도 노출 OFF/ON | 경계 입자 감소 % | 경계 에너지 감소 % | 유입 비율 감소 % |\n|---|---:|---:|---|---|---:|---:|---:|\n"
    for row in earth:
        stamp = datetime.fromtimestamp(row["omni_utc_s"], timezone.utc).strftime(" %H:%M UTC") if row["omni_utc_s"] else ""
        off, on = row["off_geo_exposed"], row["on_geo_exposed"]
        geo = "N/A" if off is None or on is None else f"{off}/{row['seeds_expected']} · {on}/{row['seeds_expected']}"
        doc1 += f"| {row['distance_rp']:.0f} Rp · {condition_label(row['level'])}{stamp} | {display(row['moment'])} | {row['seeds_valid']}/{row['seeds_expected']} | {display_interval(row['off_standoff_m'])} → {display_interval(row['on_standoff_m'])} | {geo} | {display_interval(row['eta_particle_pct'])} | {display_interval(row['eta_energy_pct'])} | {display_interval(row['eta_entry_pct'])} |\n"
    if not earth:
        doc1 += "| 완료된 유효 조건 없음 | N/A | N/A | N/A | N/A | N/A | N/A | N/A |\n"
    doc1 += "\n표의 값은 평균 [95% Student t 구간]이며, 요청된 seed가 모두 수치적으로 유효하고 그림자 반복이 수렴한 조건만 표시한다. 지역별 원자료는 JSON에 보관한다. 정지궤도 수치는 노출된 seed 수다. 유입 비율은 각 분기의 내부 껍질 가중 수를 그 분기의 노출면 가중 수로 나눈 값이다.\n\n"
    if not any(row["quantitative"] and row["level"] == "Storm2015" and row["omni_utc_s"] for row in earth):
        doc1 += "**정량 기준을 충족한 OFF/ON 시계열 점이 없어 아래 그래프에는 Shue 기준선과 정지궤도만 표시된다.**\n\n"
    doc1 += f"[2015 사건 그래프](validation/shield-experiments/reference-storm{suffix}.png) · [그래프 데이터](validation/shield-experiments/reference-storm{suffix}.csv)\n"
    doc2 = "# 실험 2 · 행성 고유 자기장 없이 위성만 사용\n\n" + shared
    doc2 += "\n행성은 자기장을 끈 지구와 화성이다. 실제 화성의 전리층 유도 자기권이 빠져 있어 위성 OFF 기준 노출량이 실제보다 클 수 있다. 최솟값은 각 모멘트에서 seed의 95% 신뢰구간 하한이 목표를 넘은 첫 시험점이다. 평균 보간은 불확실성과 별도로 보관한다.\n\n"
    doc2 += "| 행성 | 거리 Rp | 태양풍 | 모델 | 지표 | 목표 | 95% 하한 기준 A·m² | 평균 보간 A·m² | 이론 A·m² | 하한 기준/이론 | 상태 |\n|---|---:|---|---|---|---:|---:|---:|---:|---:|---|\n"
    for row in minima:
        metric = "원반 입자" if row["metric"] == "eta_disk_particle_pct" else "표면 에너지"
        doc2 += f"| {row['planet']} | {row['distance_rp']:.0f} | {condition_label(row['level'])} | {row['field_model']} | {metric} | {row['target_pct']:.0f}% | {display(row['min_moment_ci'])} | {display(row['min_moment_mean'])} | {display(row['theory_required_moment'])} | {display(row['ci_to_theory_ratio'])} | {row['status']} |\n"
    if not minima:
        doc2 += "| 완료된 조건 없음 | N/A | N/A | N/A | N/A | N/A | N/A | N/A | N/A | N/A | N/A |\n"
    doc2 += f"\n[원반·표면 최소 모멘트 CSV](validation/shield-experiments/reference-experiment2-minima{suffix}.csv)\n\n"
    for name, graph in graphs.items():
        if name.startswith("reference-storm"):
            continue
        doc2 += f"- [{graph['title']}](validation/shield-experiments/{name}{suffix}.png) · [그래프 데이터](validation/shield-experiments/{name}{suffix}.csv)\n"
    return doc1, doc2


def render_graphs(graph_path: Path, output: Path, suffix: str) -> None:
    godot = Path(r"C:\Users\woolr\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe")
    script = PROJECT / ".scratch/shield-experiments/render_reference_graphs.gd"
    environment = isolated_environment()
    command = [str(godot), "--headless", "--path", str(PROJECT), "--script", str(script), "--", str(graph_path), str(output)]
    if suffix:
        command.append(suffix)
    flags = subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0
    result = subprocess.run(command, capture_output=True, text=True, encoding="utf-8", errors="replace", env=environment, timeout=300, creationflags=flags)
    if result.returncode != 0 or "SCRIPT ERROR" in result.stderr or "SCRIPT ERROR" in result.stdout:
        raise RuntimeError(f"그래프 생성 실패 ({result.returncode}): {result.stdout}\n{result.stderr}")
    for name in read_json(graph_path):
        if not (output / f"{name}{suffix}.png").is_file() or not (output / f"{name}{suffix}.csv").is_file():
            raise RuntimeError(f"그래프 파일이 누락됐습니다: {name}")


def save_outputs(run: dict[str, Any], output: Path, docs: Path, allow_partial: bool, render: bool = False) -> dict[str, Any]:
    if run["missing"] and not allow_partial:
        raise ValueError(f"미완료: {run['completed_cells']}/{run['expected_cells']}칸. --partial 없이 최종 결과를 만들지 않습니다.")
    groups = summaries_by_dataset(run)
    earth = earth_groups(groups.get("experiment1-main", {}).get("cells", []) + groups.get("experiment1-storm", {}).get("cells", []))
    disk = groups.get("experiment2-earth", {}).get("disk_summary", []) + groups.get("experiment2-mars", {}).get("disk_summary", [])
    surface = groups.get("experiment2-earth", {}).get("surface_summary", []) + groups.get("experiment2-mars", {}).get("surface_summary", [])
    theories = {}
    for dataset in ("experiment2-earth", "experiment2-mars"):
        for row in groups.get(dataset, {}).get("minimum_moments", []):
            theories[group_key(row)] = row.get("theory_required_moment")
    minima = []
    expected_counts = expected_moment_counts(run)
    for rows, metric in ((disk, "eta_disk_particle_pct"), (surface, "eta_surface_energy_pct")):
        for target in (50.0, 90.0):
            minima.extend(minimum_moments(rows, target, theories, expected_counts, metric))
    graphs = build_graphs(earth, disk, surface)
    partial_suffix = "" if not run["missing"] else "-partial-" + datetime.now(KST).strftime("%Y%m%d-%H%M%S")
    output.mkdir(parents=True, exist_ok=True)
    data_path = output / f"reference-results{partial_suffix}.json"
    csv_path = output / f"reference-experiment2-minima{partial_suffix}.csv"
    graph_path = output / f"reference-graphs{partial_suffix}.json"
    content = {"status": "complete" if not run["missing"] else "partial", "completed_cells": run["completed_cells"],
               "expected_cells": run["expected_cells"], "stopped": run.get("stopped", False), "missing_task_ids": run["missing"], "launch": run["launch"],
               "source_sha256": run["source_sha256"], "partial_checkpoints": {key: entry["checkpoint"] for key, entry in run["partial"].items()},
               "datasets": groups, "earth_groups": earth, "experiment2_minima": minima}
    paths = [docs / f"SHIELD_EXPERIMENT1_RESULT{partial_suffix}.md", docs / f"SHIELD_EXPERIMENT2_RESULT{partial_suffix}.md"]
    for path in (data_path, csv_path, graph_path, *paths):
        if path.exists():
            raise FileExistsError(f"기존 결과를 덮어쓰지 않습니다: {path}")
    write_new(data_path, json.dumps(content, ensure_ascii=False, indent=2, allow_nan=False) + "\n")
    fields = ["planet", "distance_rp", "level", "field_model", "metric", "target_pct", "min_moment_ci", "min_moment_mean", "theory_required_moment", "ci_to_theory_ratio", "valid_points", "excluded_points", "status"]
    with csv_path.open("x", encoding="utf-8-sig", newline="") as stream:
        writer = csv.DictWriter(stream, fields)
        writer.writeheader()
        writer.writerows(minima)
    write_new(graph_path, json.dumps(graphs, ensure_ascii=False, indent=2, allow_nan=False) + "\n")
    if render:
        render_graphs(graph_path, output, partial_suffix)
    doc1, doc2 = render_documents(run, groups, minima, graphs, partial_suffix)
    write_new(paths[0], doc1)
    write_new(paths[1], doc2)
    return {"data": str(data_path), "minima_csv": str(csv_path), "graph_data": str(graph_path), "documents": [str(path) for path in paths], "graph_suffix": partial_suffix}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--snapshot", type=Path, default=PROJECT / ".scratch/shield-experiments/reference-snapshot")
    parser.add_argument("--output", type=Path, default=PROJECT / "docs/validation/shield-experiments")
    parser.add_argument("--docs", type=Path, default=PROJECT / "docs")
    parser.add_argument("--partial", action="store_true")
    parser.add_argument("--stopped", action="store_true", help="작업 종료를 확인한 부분 결과에만 사용")
    parser.add_argument("--checkpoints", type=Path, help="검증된 extract_reference_checkpoints.gd 출력 JSON")
    parser.add_argument("--no-graphs", action="store_true", help="테스트용: 그래프 그림 파일 생성을 생략")
    parser.add_argument("--status-only", action="store_true")
    args = parser.parse_args()
    if args.stopped and not args.partial:
        parser.error("--stopped는 --partial과 함께 사용하세요.")
    run = verify_and_load(args.snapshot)
    run["stopped"] = args.stopped
    if args.checkpoints:
        include_checkpoints(run, args.checkpoints)
    print(json.dumps({"completed_cells": run["completed_cells"], "expected_cells": run["expected_cells"], "missing_groups": len(run["missing"])}, ensure_ascii=False))
    if args.status_only:
        return 0
    print(json.dumps(save_outputs(run, args.output, args.docs, args.partial, render=not args.no_graphs), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
