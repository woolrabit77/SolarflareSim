extends SceneTree
const Config = preload("res://scripts/model/config.gd")
const Experiment = preload("res://scripts/shield/experiment.gd")
const Store = preload("res://scripts/shield/checkpoint_store.gd")
const IO = preload("res://scripts/controller/data_io.gd")
var passed := 0
var failed := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else: failed += 1; printerr("FAIL: " + title)
func wait_until_done(runner: Node) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while runner.active and Time.get_ticks_msec() < deadline: await process_frame
	return not runner.active
func comparable(rows: Array) -> Array:
	var copy: Array = rows.duplicate(true)
	for row in copy: row.erase("wall_s"); row.erase("backend")
	return IO.clean_json(copy)
func run() -> void:
	var directory := ProjectSettings.globalize_path("res://.scratch/shield-experiments/checkpoint-tests")
	DirAccess.make_dir_recursive_absolute(directory)
	var base := directory.path_join("shield-checkpoint-" + IO.stamp())
	var c := Config.defaults(); c.planet_field_enabled = false
	var spec := {"base": c, "geometries": ["Dipole"], "distances_m": [2 * c.radius_m], "levels": ["Quiet"], "moments": [1e12, 1e13], "seeds": 1, "gate_halfheight_r": 1.0, "target_crossings": 2, "tracers": 16, "checkpoint_base": base, "checkpoint_every": 1, "preview": true}
	var interrupted := Experiment.new(); root.add_child(interrupted); interrupted.workers = 1
	interrupted.progressed.connect(func(): if interrupted.results.size() == 1: interrupted.cancel())
	check(interrupted.start(spec).is_empty(), "checkpointed experiment starts")
	interrupted.heartbeat_ms = Time.get_ticks_msec() - 60001
	check(await wait_until_done(interrupted) and interrupted.results.size() == 1, "interrupted run preserves one completed cell")
	var path: String = interrupted.checkpoint_path
	var saved := Store.read(path, Store.fingerprints())
	check(not saved.has("error") and saved.status == "cancelled" and saved.results.size() == 1, "completed cell and cancellation status survive a checkpoint read")
	check(Store.read(path, {}).has("error"), "code fingerprint mismatch prevents an unsafe resume")
	var log := FileAccess.get_file_as_string(base + ".log")
	check(log.contains("heartbeat") and log.contains("cancelled"), "heartbeat and interruption are recorded in the run log")
	var resumed := Experiment.new(); root.add_child(resumed); resumed.workers = 1
	check(resumed.resume(path).is_empty() and await wait_until_done(resumed) and resumed.results.size() == 2, "a new runner continues only the unfinished cell")
	var full_spec := spec.duplicate(true); full_spec.checkpoint_base = base + "-full"
	var full := Experiment.new(); root.add_child(full); full.workers = 1
	check(full.start(full_spec).is_empty() and await wait_until_done(full) and full.results.size() == 2, "uninterrupted comparison run completes")
	check(comparable(resumed.results) == comparable(full.results), "resumed and uninterrupted runs produce identical scientific results")
	var finished_time: float = full.elapsed_s()
	await create_timer(0.05).timeout
	check(full.elapsed_s() == finished_time, "completed run time excludes later idle time")
	var tampered := IO.read_json(resumed.checkpoint_path)
	tampered.results_base64 += "A"
	var tampered_path := "%s-%08d.json" % [base + "-tampered", int(tampered.sequence)]
	IO.write_json(tampered_path, tampered)
	check(Store.read(tampered_path, Store.fingerprints()).has("error"), "damaged checkpoint payload is rejected")
	interrupted.queue_free(); resumed.queue_free(); full.queue_free(); await process_frame
	print("VERIFICATION: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
