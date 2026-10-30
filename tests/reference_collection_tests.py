"""Focused checks for post-processing existing, checkpointed experiment output."""
from __future__ import annotations

import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODULE_PATH = ROOT / ".scratch/shield-experiments/collect_reference_results.py"
spec = importlib.util.spec_from_file_location("reference_collection", MODULE_PATH)
collector = importlib.util.module_from_spec(spec)
assert spec and spec.loader
spec.loader.exec_module(collector)


class ReferenceCollectionTests(unittest.TestCase):
    def row(self, moment: float, mean: float, lower: float, eligible: bool = True) -> dict:
        return {"geometry": "Dipole", "distance_m": 12 * 6371000.0, "level": "Quiet", "field_model": "confined",
                "measurement_kind": "planet_disk", "planet": "Earth", "planet_radius_m": 6371000.0,
                "distance_au": 1.0, "moment": moment, "metric_key": "eta_disk_particle_pct",
                "eligible_minimum": eligible, "preview": False, "seeds": 4 if eligible else 3,
                "expected_seeds": 4, "excluded_numerical_cells": 0 if eligible else 1, "error_cells": 0,
                "mean_pct": mean, "ci_low_pct": lower, "ci_high_pct": mean + 5.0}

    def test_minimum_uses_ci_and_does_not_interpolate_across_exclusion(self) -> None:
        rows = [self.row(1e20, 20, 10), self.row(1e21, 60, 51), self.row(1e22, 95, 85)]
        theories = {collector.group_key(rows[0]): 1e19}
        fifty = collector.minimum_moments(rows, 50.0, theories)[0]
        self.assertEqual(fifty["min_moment_ci"], 1e21)
        self.assertAlmostEqual(fifty["ci_to_theory_ratio"], 100.0)
        ninety = collector.minimum_moments(rows, 90.0, theories)[0]
        self.assertIsNone(ninety["min_moment_ci"])
        self.assertTrue(1e21 < ninety["min_moment_mean"] < 1e22)
        rows[1] = self.row(1e21, 60, 51, eligible=False)
        excluded = collector.minimum_moments(rows, 90.0, theories)[0]
        self.assertIsNone(excluded["min_moment_mean"])
        self.assertIn("1점 제외", excluded["status"])
        partial = collector.minimum_moments(rows[:2], 50.0, theories, {collector.group_key(rows[0]): 3})[0]
        self.assertIsNone(partial["min_moment_ci"])
        self.assertIn("미완료", partial["status"])
        unstarted = collector.minimum_moments([], 90.0, theories, {collector.group_key(rows[0]): 5}, "eta_disk_particle_pct")[0]
        self.assertIsNone(unstarted["min_moment_ci"])
        self.assertIn("미착수", unstarted["status"])

    def test_earth_summary_requires_all_seeds_and_preserves_entry_ratio(self) -> None:
        base = {"geometry": "Dipole", "distance_m": 30 * 6371000.0, "level": "Severe", "field_model": "confined",
                "measurement_kind": "planet_exposure", "planet": "Earth", "planet_radius_m": 6371000.0,
                "moment": 1e21, "expected_seeds": 4, "preview": False, "numerically_reliable": True,
                "shadow_converged": True, "off_standoff_m": 7 * 6371000.0, "on_standoff_m": 8 * 6371000.0,
                "eta_particle_pct": 20.0, "eta_energy_pct": 10.0, "eta_entry_pct": -60.0,
                "eta_entry_weight_pct": 20.0, "off_geo_exposed": False, "on_geo_exposed": False}
        rows = [dict(base) for _ in range(4)]
        group = collector.earth_groups(rows)[0]
        self.assertTrue(group["quantitative"])
        self.assertEqual(group["eta_entry_pct"]["mean"], -60.0)
        self.assertEqual(collector.display_interval(group["eta_entry_pct"]), "-60 [-60, -60]")
        self.assertEqual(group["eta_entry_weight_pct"]["mean"], 20.0)
        rows[0]["shadow_converged"] = False
        group = collector.earth_groups(rows)[0]
        self.assertFalse(group["quantitative"])
        self.assertIsNone(group["eta_particle_pct"]["mean"])

    def test_negative_intervals_survive_graph_data(self) -> None:
        row = self.row(1e20, -20.0, -30.0)
        row["ci_high_pct"] = -10.0
        graph = collector.build_graphs([], [row], [])["reference-earth-12rp-quiet-disk"]
        point = graph["series"][0]["points"][0]
        self.assertEqual((point["lo"], point["hi"]), (-30.0, -10.0))

    def test_shard_is_validated_and_tampering_is_rejected(self) -> None:
        sample = self.row(1e20, 50.0, 40.0, eligible=False)
        sample.update(preview=True, seeds=1, expected_seeds=1, excluded_numerical_cells=0)
        surface = dict(sample, metric_key="eta_surface_energy_pct")
        saved_spec = {"base": {"field_model": "confined", "measurement_kind": "planet_disk", "reconnection_entry": "off",
                               "shadow_pressure_enabled": False, "planet_field_enabled": False, "planet": "Earth",
                               "radius_m": 6371000.0, "distance_au": 1.0},
                      "geometries": ["Dipole"], "distances_m": [12 * 6371000.0], "levels": ["Quiet"],
                      "moments": [1e20], "seeds": 1, "tracers": 16, "target_crossings": 2,
                      "both_models": False, "event_times": [], "gate_halfheight_r": 2.0, "exclude": [],
                      "reference_priority_script_sha256": "b" * 64}
        payload = {"shield_experiment": {"spec": saved_spec, "cells": [{"cell_index": 0}], "summary": [sample],
                                         "disk_summary": [sample], "surface_summary": [surface],
                                         "minimum_moments": [dict(sample, theory_required_moment=1e19)]}}
        test_root = ROOT / ".scratch/shield-experiments"
        folder = Path(tempfile.mkdtemp(prefix="collect-test-", dir=test_root)).resolve()
        self.assertTrue(folder.is_relative_to(test_root.resolve()))
        report_folder = folder / "docs/validation/shield-experiments"
        parts = report_folder / "reference-parts"
        parts.mkdir(parents=True)
        task = {"id": "smoke-001", "dataset": "experiment2-earth", "cells": len(payload["shield_experiment"]["cells"]),
                "spec": payload["shield_experiment"]["spec"]}
        schedule = {"chosen_stage": 0, "options": [{"stage": 0, "assignment": {"lanes": [{"tasks": [task]}]}}]}
        schedule_path = report_folder / "reference-schedule.json"
        schedule_path.write_text(json.dumps(schedule), encoding="utf-8")
        (report_folder / "reference-launch.json").write_text(json.dumps({"schedule_sha256": collector.sha256(schedule_path)}), encoding="utf-8")
        result_path = parts / "smoke-result.json"
        result_path.write_text(json.dumps(payload), encoding="utf-8")
        marker = {"task_id": task["id"], "dataset": task["dataset"], "result_json": str(result_path),
                  "result_sha256": collector.sha256(result_path), "completed": task["cells"], "total": task["cells"],
                  "source_sha256": {"fixture": "a" * 64}, "priority_script_sha256": "b" * 64}
        (parts / "done-smoke-001.json").write_text(json.dumps(marker), encoding="utf-8")
        (parts / "priority-done-smoke-001.json").write_text(json.dumps(marker), encoding="utf-8")
        run = collector.verify_and_load(folder)
        self.assertFalse(run["missing"])
        self.assertEqual(run["completed_cells"], 1, "normal and priority copies of one task must not be counted twice")
        output = collector.save_outputs(run, folder / "result", folder / "reports", False)
        summary = collector.read_json(Path(output["data"]))
        self.assertEqual(summary["completed_cells"], 1)
        self.assertTrue(all(row["min_moment_ci"] is None for row in summary["experiment2_minima"]))
        self.assertTrue(Path(output["graph_data"]).is_file())
        godot = Path(r"C:\Users\woolr\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe")
        if godot.is_file():
            collector.render_graphs(Path(output["graph_data"]), folder / "result", "")
            self.assertTrue((folder / "result/reference-storm.png").is_file())
            self.assertTrue((folder / "result/reference-earth-12rp-quiet-disk.csv").is_file())
        unfinished = collector.verify_and_load(folder)
        unfinished["completed"] = {}; unfinished["missing"] = [task["id"]]; unfinished["completed_cells"] = 0
        checkpoint = folder / "saved-checkpoint.json"
        checkpoint.write_text("checkpoint fixture", encoding="utf-8")
        extracted = {"schema": "shield-reference-partial-checkpoints/1", "schedule_sha256": unfinished["launch"]["schedule_sha256"], "cells": 1,
                     "source_sha256": marker["source_sha256"], "tasks": {task["id"]: {"dataset": task["dataset"],
                     "checkpoint": str(checkpoint), "checkpoint_sha256": collector.sha256(checkpoint), "total": 1, "completed": 1,
                     "payload": payload["shield_experiment"]}}}
        extraction = folder / "extracted.json"
        extraction.write_text(json.dumps(extracted), encoding="utf-8")
        fresh = json.loads(json.dumps(extracted))
        collector.include_checkpoints(unfinished, extraction, verifier=lambda _: fresh)
        self.assertEqual(unfinished["completed_cells"], 1)
        self.assertTrue(collector.summaries_by_dataset(unfinished)["experiment2-earth"]["cells"][0]["reference_partial_group"])
        extracted["tasks"][task["id"]]["payload"]["disk_summary"][0]["mean_pct"] = 99.0
        extraction.write_text(json.dumps(extracted), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "추출 자료가 현재 검증된 체크포인트와 다릅니다"):
            collector.include_checkpoints(unfinished, extraction, verifier=lambda _: fresh)
        extraction.write_text(json.dumps(fresh), encoding="utf-8")
        checkpoint.write_text("tampered checkpoint", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "체크포인트 지문 불일치"):
            collector.include_checkpoints(unfinished, extraction, verifier=lambda _: fresh)
        # A valid result checksum alone does not prove that the physical base
        # conditions (planet, field, wind, reconnection, etc.) match the plan.
        changed_payload = json.loads(json.dumps(payload))
        changed_payload["shield_experiment"]["spec"]["base"]["planet"] = "Mars"
        result_path.write_text(json.dumps(changed_payload), encoding="utf-8")
        marker["result_sha256"] = collector.sha256(result_path)
        (parts / "done-smoke-001.json").write_text(json.dumps(marker), encoding="utf-8")
        (parts / "priority-done-smoke-001.json").write_text(json.dumps(marker), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "계획과 실제 설정 불일치: smoke-001 / base"):
            collector.verify_and_load(folder)
        changed_payload = json.loads(json.dumps(payload))
        changed_payload["shield_experiment"]["spec"]["gate_halfheight_r"] = 99.0
        result_path.write_text(json.dumps(changed_payload), encoding="utf-8")
        marker["result_sha256"] = collector.sha256(result_path)
        (parts / "done-smoke-001.json").write_text(json.dumps(marker), encoding="utf-8")
        (parts / "priority-done-smoke-001.json").write_text(json.dumps(marker), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "계획과 실제 설정 불일치: smoke-001 / gate_halfheight_r"):
            collector.verify_and_load(folder)
        result_path.write_text(json.dumps(payload), encoding="utf-8")
        marker["result_sha256"] = collector.sha256(result_path)
        (parts / "done-smoke-001.json").write_text(json.dumps(marker), encoding="utf-8")
        (parts / "priority-done-smoke-001.json").write_text(json.dumps(marker), encoding="utf-8")
        result_path.write_text(result_path.read_text(encoding="utf-8") + " ", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "지문 불일치"):
            collector.verify_and_load(folder)
        print("COLLECTION_FIXTURE:", folder)


if __name__ == "__main__":
    unittest.main(verbosity=2)
