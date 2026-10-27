extends SceneTree
const Omni = preload("res://scripts/shield/omni_storm.gd")
const Config = preload("res://scripts/model/config.gd")
const EM = preload("res://scripts/physics/em.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
var passed := 0
var failed := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else: failed += 1; printerr("FAIL: " + label)
func run() -> void:
	var rows := Omni.valid_rows()
	check(rows.size() == 114, "use only the 114 original quality-flagged OMNI rows")
	var peak := Omni.peak(rows)
	check(peak.utc_s == 1426591800.0 and absf(Omni.dynamic_pressure(peak) * 1e9 - 19.35941) < 0.001, "pick the observed 2015-03-17 11:30 UTC dynamic-pressure maximum")
	var selection := Omni.representatives(rows)
	check(selection.any(func(row): return row.utc_s == peak.utc_s), "representative steady cases include the peak")
	check(selection.all(func(row): return row.valid and row.imf_flag == 1 and row.sw_flag == 1), "representatives contain no invalid or interpolated rows")
	var selected := Omni.select_times(rows, [selection[0].utc_s, peak.utc_s])
	check(not selected.has("error") and selected.rows.size() == 2, "explicit observed times resolve to separate steady inputs")
	check(Omni.select_times(rows, [int(peak.utc_s) + 1]).has("error"), "unobserved timestamps are rejected, not interpolated")
	var base := Config.defaults()
	var experiment := Experiment.new()
	var spec := {"base": base, "geometries": ["Dipole"], "distances_m": [30.0 * base.radius_m], "levels": ["Storm2015"], "moments": [1e20], "seeds": 1, "gate_halfheight_r": 2.0, "event_times": [selection[0].utc_s, peak.utc_s], "tracers": 16, "target_crossings": 2}
	var cells := experiment.build_cells(spec)
	check(cells.size() == 2 and cells[0].meta.omni_utc_s != cells[1].meta.omni_utc_s and absf(cells[1].meta.shue_rp - 7.33156) < 0.001, "each chosen time produces its own cell and Shue comparison")
	var first: Dictionary = cells[0].meta.duplicate(); first.merge({"eta_particle_pct": 10.0, "off_crossings": 100, "on_crossings": 90})
	var second: Dictionary = cells[1].meta.duplicate(); second.merge({"eta_particle_pct": 20.0, "off_crossings": 100, "on_crossings": 80})
	check(Experiment.aggregate([first, second]).size() == 2, "different timestamps are never averaged into the same result")
	experiment.free()
	var result := Omni.apply_row(Config.defaults(), peak)
	var c: Dictionary = result.config
	var b := EM.mul(EM.direction(c.imf_angle_deg, c.imf_elevation_deg), c.imf_1au_t)
	var same := true
	for i in range(3): same = same and absf(b[i] - peak.b_t[i]) < 1e-20
	check(same, "local three-component IMF is reconstructed without a coordinate swap")
	check(absf(Omni.shue_1998_rp(peak) - 7.33156) < 0.001, "Shue comparison uses GSM north component and measured dynamic pressure")
	var mars := Config.planet(Config.defaults(), "Mars")
	check(Omni.apply_row(mars, peak).has("error"), "1 AU Earth observation is not silently used at Mars")
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
