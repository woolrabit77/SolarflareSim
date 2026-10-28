extends RefCounted
## Versioned, lossless cell-level checkpoints. Existing checkpoints are never
## overwritten: a crash can leave at most an incomplete .tmp file.
const IO = preload("res://scripts/controller/data_io.gd")
const SCHEMA := "shield-experiment-checkpoint/1"
const CODE_PATHS := [
	"res://project.godot", "res://scripts/model/config.gd", "res://scripts/controller/simulation.gd", "res://scripts/controller/data_io.gd", "res://scripts/physics/em.gd", "res://scripts/physics/fields.gd",
	"res://scripts/physics/solar_source.gd", "res://scripts/physics/particle_engine.gd", "res://scripts/physics/native_accelerator.gd",
	"res://scripts/shield/confined_field.gd", "res://scripts/shield/curved_shield_fit.gd", "res://scripts/shield/scaling.gd",
	"res://scripts/shield/experiment.gd", "res://scripts/shield/cell_job.gd", "res://scripts/shield/shadow_pressure.gd",
	"res://scripts/shield/trapped_validation.gd", "res://scripts/shield/checkpoint_store.gd", "res://scripts/shield/omni_storm.gd", "res://scripts/shield/shield_lab.gd", "res://scripts/shield/shield_view.gd", "res://scripts/shield/chart.gd", "res://scripts/shield/graph_export.gd", "res://scripts/shield/report_bundle.gd",
	"res://native/kernel_model.h", "res://native/kernel_source.h", "res://native/batch_kernel.h", "res://native/accelerator.c", "res://native/bin/solar_wind.dll",
	"res://assets/research/shield-curved-projector.json", "res://assets/research/omni-event.json", "res://assets/research/shield-performance-calibration.json"]

static func fingerprints() -> Dictionary:
	var hashes := {}
	for path in CODE_PATHS: hashes[path] = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "unavailable"
	if OS.has_feature("template"):
		var executable := OS.get_executable_path()
		var native_library := executable.get_base_dir().path_join("solar_wind.dll")
		hashes["exported_executable"] = FileAccess.get_sha256(executable) if FileAccess.file_exists(executable) else "unavailable"
		hashes["exported_native_library"] = FileAccess.get_sha256(native_library) if FileAccess.file_exists(native_library) else "unavailable"
	return hashes

static func new_base() -> String:
	return IO.directory().path_join("shield-checkpoint-" + IO.stamp())

static func write(base: String, sequence: int, spec: Dictionary, results: Array, total: int, elapsed_s: float, status: String, hashes: Dictionary) -> Dictionary:
	var number := sequence
	var path := "%s-%08d.json" % [base, number]
	while FileAccess.file_exists(path): number += 1; path = "%s-%08d.json" % [base, number]
	var spec_bytes := Marshalls.raw_to_base64(var_to_bytes(spec))
	var results_bytes := Marshalls.raw_to_base64(var_to_bytes(results))
	var elapsed_text := str(elapsed_s)
	var checksum := (spec_bytes + "|" + results_bytes + "|" + str(total) + "|" + str(number) + "|" + elapsed_text + "|" + status).sha256_text()
	var data := {"schema": SCHEMA, "status": status, "sequence": number, "checkpoint_base": base, "total": total, "completed": results.size(), "elapsed_s": elapsed_s,
		"elapsed_s_text": elapsed_text,
		"saved_at": Time.get_datetime_string_from_system(), "source_sha256": hashes, "spec": spec, "spec_base64": spec_bytes, "results_base64": results_bytes, "payload_sha256": checksum,
		"encoding": "Godot Variant bytes, objects disabled; base64 preserves exact Float64 and result state"}
	var temporary := path + ".tmp"
	var error := IO.write_json(temporary, data)
	if not error.is_empty(): return {"error": error}
	if DirAccess.rename_absolute(temporary, path) != OK: return {"error": "체크포인트를 확정하지 못했습니다: " + temporary}
	return {"path": path, "sequence": number}

static func read(path: String, hashes: Dictionary) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 268435456: return {"error": "체크포인트를 읽을 수 없거나 256 MiB를 넘습니다."}
	file.close()
	var data := IO.read_json(path)
	if data.has("error") or data.get("schema", "") != SCHEMA or not data.get("spec_base64") is String or not data.get("results_base64") is String: return {"error": "체크포인트 형식이 올바르지 않습니다."}
	if data.get("source_sha256", {}) != hashes: return {"error": "현재 코드 또는 커널 지문이 달라 이 체크포인트를 이어갈 수 없습니다."}
	var suffix := "-%08d.json" % int(data.get("sequence", -1))
	if not path.ends_with(suffix): return {"error": "체크포인트 파일 이름과 순서가 일치하지 않습니다."}
	if not data.get("elapsed_s_text") is String or not data.elapsed_s_text.is_valid_float(): return {"error": "체크포인트 경과 시간이 올바르지 않습니다."}
	var expected: String = (data.spec_base64 + "|" + data.results_base64 + "|" + str(int(data.total)) + "|" + str(int(data.sequence)) + "|" + data.elapsed_s_text + "|" + str(data.status)).sha256_text()
	if data.get("payload_sha256", "") != expected: return {"error": "체크포인트 데이터 검증에 실패했습니다."}
	var spec: Variant = bytes_to_var(Marshalls.base64_to_raw(data.spec_base64))
	var results: Variant = bytes_to_var(Marshalls.base64_to_raw(data.results_base64))
	if not spec is Dictionary or not results is Array or results.size() != int(data.completed) or results.size() > int(data.total): return {"error": "체크포인트의 설정 또는 완료 칸이 손상됐습니다."}
	return {"spec": spec, "results": results, "total": int(data.total), "elapsed_s": data.elapsed_s_text.to_float(), "status": data.status, "sequence": int(data.sequence), "checkpoint_base": path.substr(0, path.length() - suffix.length()), "path": path}

static func latest(directory: String = "") -> String:
	var folder := IO.directory() if directory.is_empty() else directory
	var newest := ""; var modified := -1
	for name in DirAccess.get_files_at(folder):
		if not name.begins_with("shield-checkpoint-") or not name.ends_with(".json"): continue
		var path := folder.path_join(name)
		var stamp := FileAccess.get_modified_time(path)
		if stamp > modified or (stamp == modified and path > newest): newest = path; modified = stamp
	return newest

static func log_line(base: String, message: String) -> String:
	var path := base + ".log"
	var file := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE_READ)
	if file == null: return "진행 기록을 열 수 없습니다: " + path
	file.seek_end(); file.store_line(Time.get_datetime_string_from_system() + " " + message); file.flush()
	return "" if file.get_error() == OK else "진행 기록 쓰기 실패: " + path
