# 정적 소스 색인

기준 commit: `ab3223f16b9e192312a3edbe82d798bf772a7771`.
정규식으로 추출한 함수·상태·리소스 참조다. 동적 호출의 완전성이나 테스트 통과를 뜻하지 않는다.

## scripts/controller/data_io.gd

SHA-256: `c234784967d5885bea5bf3f60695b66334cdde3895fb1aa346e4f281aea893da`

### 함수

- L7: `static func directory() -> String:`
- L18: `static func stamp() -> String:`
- L21: `static func clean_json(value: Variant) -> Variant:`
- L36: `static func write_json(path: String, value: Dictionary) -> String:`
- L44: `static func read_json(path: String) -> Dictionary:`
- L53: `static func metadata(c: Dictionary, frozen_domain: Dictionary = {}) -> Dictionary:`
- L72: `static func export_run(sim: RefCounted, prefix: String = "run") -> Dictionary:`
- L118: `static func save_config(path: String, c: Dictionary) -> String:`
- L121: `static func export_latitude(sim: RefCounted) -> Dictionary:`
- L136: `static func load_config(path: String) -> Dictionary:`
- L146: `static func save_recording(path: String, sim: RefCounted) -> String:`
- L165: `static func validate_snapshot(state: Variant) -> String:`
- L235: `static func load_recording(path: String) -> Dictionary:`

### 리소스 참조

- L2: `res://scripts/model/config.gd`
- L3: `res://scripts/physics/solar_source.gd`
- L4: `res://scripts/physics/em.gd`

## scripts/controller/mhd_completion_job.gd

SHA-256: `99cbf4772b66affd52b5b6ee389ed2995ba9586fb703e96c25f344d6fee5b70e`

### 함수

- L8: `func convert(folder: String) -> void:`

### 지속 상태

- L6: `var result: Dictionary={}`

### 리소스 참조

- L3: `res://scripts/model/mhd_output.gd`
- L4: `res://scripts/model/mhd_observer_match.gd`
- L5: `res://scripts/controller/data_io.gd`

## scripts/controller/mhd_job.gd

SHA-256: `71430a9e0933e3273fd67f3db5a635033d67dd48f16a604acdf395e820ee90fa`

### 함수

- L15: `func executable(name: String) -> String:`
- L20: `func start(event_case: RefCounted=null) -> String:`
- L40: `func cancel() -> void:`
- L46: `func _process(delta: float) -> void:`
- L74: `func log_tail() -> String:`
- L80: `static func describe_progress(log_text: String,info: Dictionary={}) -> String:`
- L93: `func _exit_tree() -> void:`

### 지속 상태

- L5: `var folder: String=""`
- L6: `var state: String="idle"`
- L7: `var message: String="계산 전 · CPU 3D MHD"`
- L8: `var pid: int=-1`
- L9: `var task: int=-1`
- L10: `var parser: RefCounted`
- L11: `var elapsed: float=0`
- L12: `var last_status: String=""`
- L13: `var case_info: Dictionary={}`

### 리소스 참조

- L34: `res://assets/research/earth-pressure-pulse.in`
- L65: `res://scripts/controller/mhd_completion_job.gd`

## scripts/controller/mhd_package_check.gd

SHA-256: `3ebc3c448d7c46b3a18ac04531553cb2bc1efa66d594c4751c21a3c177acdd16`

### 함수

- L5: `func run() -> void:`

### 리소스 참조

- L3: `res://scripts/controller/mhd_job.gd`
- L11: `res://assets/research/earth-pressure-pulse.in`

## scripts/controller/physics_job.gd

SHA-256: `66f4b97b18caa55a32b1a75c8058e8ab780a16d9f74c0f5f3fe0478a00c28a35`

### 함수

- L7: `func advance(config: Dictionary, state: Dictionary, controls: Dictionary, elapsed: float) -> void:`

### 지속 상태

- L5: `var result: Dictionary = {}`

### 리소스 참조

- L3: `res://scripts/controller/simulation.gd`
- L4: `res://scripts/view/field_geometry.gd`

## scripts/controller/physics_runner.gd

SHA-256: `2ef4b291e4b94dc6850256de1d068ad6bac4147ecca3a7ebb4a5178f036c0c70`

### 함수

- L16: `func invalidate() -> void:`
- L22: `func _exit_tree() -> void:`
- L25: `func eligible(sim: RefCounted) -> bool:`
- L28: `func tick(sim: RefCounted, delta: float, enabled: bool = true, magnetic_geometry: Dictionary = {}) -> void:`

### 지속 상태

- L3: `var task: int=-1`
- L4: `var job: RefCounted`
- L5: `var token: Dictionary={}`
- L6: `var debt: float=0.0`
- L7: `var last_job_ms: float=0.0`
- L8: `var publish_ms: float=0.0`
- L9: `var published_batches: int=0`
- L10: `var generation: int=0`
- L12: `var launch_elapsed: float=0.0`
- L13: `var launched_batches: int=0`
- L14: `var published_geometry: Dictionary={}`

### 리소스 참조

- L2: `res://scripts/controller/physics_job.gd`

## scripts/controller/research_load_job.gd

SHA-256: `109ec76c17bcab31c79295f7771b5b6df31fbf1875002836b93d67f8c5023d75`

### 함수

- L4: `func load_path(path: String) -> void:`

### 지속 상태

- L2: `var dataset: RefCounted`
- L3: `var error: String=""`

### 리소스 참조

- L5: `res://scripts/model/research_dataset.gd`

## scripts/controller/research_player.gd

SHA-256: `84948bf1acf02a905c46b1b2a9362e324ce34c5bbcdfec637545cb84217fecef`

### 함수

- L13: `func open(path: String) -> String:`
- L25: `func tick(delta: float) -> void:`
- L30: `func seek(value: float) -> void:`
- L33: `func play() -> void:`
- L38: `func field_time(t: float) -> float:`
- L44: `func start_time() -> float:`
- L47: `func end_time() -> float:`
- L50: `func position_at(t: float) -> PackedFloat64Array:`
- L60: `func load_track(path: String) -> String:`
- L78: `func probe_rows() -> Array:`
- L91: `func export_probe(base: String) -> String:`

### 지속 상태

- L3: `var dataset: RefCounted`
- L4: `var running: bool=false`
- L5: `var time: float=0.0`
- L6: `var rate: float=100.0`
- L7: `var revision: int=0`
- L8: `var probe:=PackedFloat64Array([-6.0*6.371e6,0.0,0.0])`
- L9: `var track: Array=[]`
- L10: `var track_times:=PackedFloat64Array()`
- L11: `var probe_label: String="가상 관측기"`

### 리소스 참조

- L2: `res://scripts/model/research_dataset.gd`

## scripts/controller/simulation.gd

SHA-256: `a10ec40ed688554f5ae8d5619e18df125c4cc56614c72faf87d6662a9f1022cc`

### 함수

- L34: `func _init(c: Dictionary = {}) -> void:`
- L37: `func reset(c: Dictionary) -> bool:`
- L65: `func step() -> bool:`
- L83: `func after_advance(elapsed: float) -> void:`
- L99: `func next_source_event() -> float:`
- L102: `func in_transit() -> bool:`
- L105: `func advance_transit(target_time: float) -> bool:`
- L119: `func tick(delta: float) -> void:`
- L146: `func reductions() -> Dictionary:`
- L149: `func sample_history() -> void:`
- L153: `func current_row() -> Dictionary:`
- L166: `func snapshot() -> Dictionary:`
- L169: `func restore(s: Dictionary, bump_revision: bool = true) -> void:`
- L187: `func apply_live_satellite(patch: Dictionary) -> String:`
- L222: `func start_recording() -> void:`
- L235: `func seek(index: int) -> void:`
- L242: `func resume_from_replay() -> void:`

### 지속 상태

- L6: `var config: Dictionary`
- L7: `var initial_config: Dictionary`
- L8: `var live_events: Array = []`
- L9: `var field_revision: int = 0`
- L10: `var off: RefCounted`
- L11: `var on: RefCounted`
- L12: `var running: bool = false`
- L13: `var speed: float = 20.0`
- L14: `var transit_speed: float = 43200.0`
- L15: `var analytical_segments: int = 0`
- L16: `var accumulator: float = 0.0`
- L17: `var history: Array = []`
- L18: `var recording: bool = false`
- L19: `var frames: Array = []`
- L20: `var record_origin: Dictionary = {}`
- L21: `var record_start_time: float = 0.0`
- L22: `var record_initial_step: int = 0`
- L23: `var record_phase: float = 0.0`
- L24: `var recording_bytes: int = 0`
- L25: `var record_frame_offset: int = 0`
- L26: `var record_generation: int = 0`
- L27: `var stop_time_s: float = INF`
- L28: `var step_index: int = 0`
- L29: `var replay_index: int = -1`
- L30: `var last_error: String = ""`
- L31: `var last_history_time: float = -1.0`
- L32: `var busy: bool = false`

### 리소스 참조

- L2: `res://scripts/model/config.gd`
- L3: `res://scripts/physics/particle_engine.gd`
- L4: `res://scripts/physics/fields.gd`
- L5: `res://scripts/physics/solar_source.gd`

## scripts/controller/sweep.gd

SHA-256: `dde533c17dadf6be8ce1f2168cab06ca4bb8bb29918362bf0c754e77275f1ce2`

### 함수

- L15: `func start(c: Dictionary, ds: Array, ms: Array, seconds: float) -> void:`
- L26: `func begin_cell() -> void:`
- L45: `func tick() -> void:`
- L61: `func finish_cell() -> void:`
- L67: `func tick_background(runner: Node, delta: float) -> void:`
- L86: `func export_results() -> Dictionary:`

### 지속 상태

- L4: `var base_config: Dictionary`
- L5: `var distances: Array`
- L6: `var moments: Array`
- L7: `var duration: float`
- L8: `var results: Array = []`
- L9: `var index: int = 0`
- L10: `var sim: RefCounted`
- L11: `var active: bool = false`
- L12: `var error: String = ""`
- L13: `var start_time_s: float = 0.0`

### 리소스 참조

- L2: `res://scripts/controller/simulation.gd`
- L3: `res://scripts/controller/data_io.gd`

## scripts/diagnostics/event_case_results.gd

SHA-256: `ac85d3b75d143bad3d9f984dbd3d661ad7cf785a7265f5adbceaebfd2fe322c9`

### 함수

- L7: `func _initialize() -> void:run.call_deferred()`
- L8: `func run() -> void:`

### 리소스 참조

- L3: `res://scripts/model/mhd_observer_match.gd`
- L4: `res://scripts/controller/mhd_completion_job.gd`
- L5: `res://scripts/model/matched_event.gd`
- L6: `res://scripts/controller/data_io.gd`
- L23: `res://assets/research/event-mms1-trajectory.json`
- L24: `res://assets/research/earth-event-20230424.json`
- L28: `res://assets/research/event-comparison-20230424.json`
- L32: `res://assets/research/earth-event-20230424.json`
- L32: `res://assets/research/event-comparison-20230424.json`
- L33: `res://docs/validation/event-mhd-science.json`

## scripts/diagnostics/event_render_capture.gd

SHA-256: `fb0ead4dce37779b1eef0fa16b34391572dcd3631a6cdb9d178e2a0e53d5ab76`

### 함수

- L3: `func settle(shell: Control,time: float) -> bool:`
- L9: `func save(shell: Control,path: String) -> void:`
- L13: `func comparison_chart(shell: Control,folder: String) -> void:`
- L38: `func run(shell: Control,folder: String) -> bool:`

### 리소스 참조

- L2: `res://scripts/controller/data_io.gd`
- L29: `res://scripts/view/matched_event_plot.gd`

## scripts/diagnostics/mhd_line_capture.gd

SHA-256: `b218c99f6977ba126627a0ef8f746403138adc76746400a06f6b20ea921d2c18`

### 함수

- L5: `func snapshot(shell: Control,path: String) -> Image:`
- L12: `func run(shell: Control,folder: String) -> bool:`

### 리소스 참조

- L3: `res://scripts/controller/data_io.gd`
- L23: `res://scripts/diagnostics/event_render_capture.gd`

## scripts/diagnostics/particle_line_capture.gd

SHA-256: `8ca9add2201107ffc04930a7d968a7229057eabafc96672c3b27cf5cfbc7a2f1`

### 함수

- L6: `func save(shell: Control,path: String) -> void:`
- L10: `func run(shell: Control,folder: String) -> bool:`

### 리소스 참조

- L3: `res://scripts/model/config.gd`
- L4: `res://scripts/controller/data_io.gd`

## scripts/diagnostics/unified_render_capture.gd

SHA-256: `335f4963134d0e886971db9d6060fa3c08bef36290f90686647ba02dc80cca20`

### 함수

- L6: `func settle_mhd(shell: Control,target: float) -> bool:`
- L15: `func save(shell: Control,path: String) -> void:`
- L20: `func run(shell: Control,folder: String) -> bool:`

### 리소스 참조

- L3: `res://scripts/model/config.gd`
- L4: `res://scripts/controller/data_io.gd`

## scripts/model/config.gd

SHA-256: `1ef0de7e02ba94378862377d6c79013616ade6ca10ef55727e7db3e5912cb25e`

### 함수

- L20: `static func defaults() -> Dictionary:`
- L48: `static func migrate(c: Dictionary) -> Dictionary:`
- L65: `static func planet(c: Dictionary, name: String) -> Dictionary:`
- L74: `static func wind_preset(c: Dictionary, name: String) -> Dictionary:`
- L80: `static func satellite_distance(c: Dictionary) -> float:`
- L87: `static func domain(c: Dictionary) -> Dictionary:`
- L90: `static func validate(c: Dictionary) -> String:`

### 리소스 참조

- L2: `res://scripts/physics/em.gd`

## scripts/model/event_mhd_case.gd

SHA-256: `d48f1a9226d1eaf03a3f6c3ba4467429364474679bca5a4a6135de0147cb73a1`

### 함수

- L13: `func load_bundle() -> String:`
- L24: `func load_data(candidate: Dictionary,trajectory: Dictionary) -> String:`
- L30: `static func validate(candidate: Dictionary,trajectory: Dictionary) -> String:`
- L62: `func initial_state() -> Dictionary:`
- L74: `static func stamp_columns(time: float) -> String:`
- L80: `func solar_wind_text() -> String:`
- L89: `func trajectory_text() -> String:`
- L97: `func parameter_text() -> String:`
- L107: `func prepare(folder: String) -> Dictionary:`

### 지속 상태

- L8: `var data: Dictionary={}`
- L9: `var track: Dictionary={}`
- L10: `var issue: String="사건 입력을 아직 읽지 않았습니다."`
- L11: `var driver_sha256: String=""`

### 리소스 참조

- L3: `res://scripts/model/research_dataset.gd`
- L4: `res://scripts/controller/data_io.gd`
- L5: `res://assets/research/event-driver-20230424.json`
- L6: `res://assets/research/event-driver-20230424.manifest.json`
- L7: `res://assets/research/event-mms1-trajectory.json`
- L104: `res://assets/research/earth-event-20230424.in`

## scripts/model/matched_event.gd

SHA-256: `ec8bb0bbe11be50c78fa50b16241912e6ba403772e6700f3f6065f438c94b049`

### 함수

- L13: `func load_path(path: String) -> String:`
- L20: `func load_data(candidate: Dictionary) -> String:`
- L35: `static func validate(c: Dictionary) -> String:`
- L66: `static func value(fields: Dictionary,key: String) -> Variant:`
- L73: `func statistics(key: String,model: String="modeled") -> Dictionary:`
- L87: `func export_to(base: String) -> String:`

### 지속 상태

- L7: `var metadata: Dictionary={}`
- L8: `var rows: Array=[]`
- L9: `var data: Dictionary={}`
- L10: `var error: String=""`

### 리소스 참조

- L3: `res://scripts/model/research_dataset.gd`
- L4: `res://scripts/model/config.gd`
- L5: `res://scripts/physics/fields.gd`
- L6: `res://scripts/physics/em.gd`

## scripts/model/mhd_observer_match.gd

SHA-256: `68e727030361af04fc132dcabdfbb85ebedd7c711b326d8a42ef2fc7eb26a4a0`

### 함수

- L9: `static func conditions_hash(params: String,orbit_hash: String) -> String:`
- L20: `static func read_completed(folder: String) -> Dictionary:`
- L40: `static func read_satellite(raw: String,start_utc: float) -> Dictionary:`
- L68: `static func sample(rows: Array,time: float) -> Dictionary:`
- L83: `static func same_position(value: Dictionary,position: Array) -> bool:`
- L91: `static func window_mean(rows: Array,time: float) -> Dictionary:`
- L101: `static func compare(native: Dictionary,control: Dictionary,reference: Dictionary) -> Dictionary:`
- L135: `static func from_folder(folder: String) -> Dictionary:`

### 리소스 참조

- L3: `res://scripts/model/research_dataset.gd`
- L4: `res://scripts/model/mhd_output.gd`
- L5: `res://scripts/controller/data_io.gd`
- L6: `res://assets/research/event-observations-20230424.json`
- L7: `res://assets/research/event-constant-observer-20230424.json`

## scripts/model/mhd_output.gd

SHA-256: `5d4670b4207b49af5899c7aae154b55d51f455aa68031b907ad13dfd988cadd2`

### 함수

- L8: `static func numbers(line: String) -> PackedFloat64Array:`
- L11: `static func section(lines: PackedStringArray,key: String,count: int) -> Array:`
- L20: `static func read_frame(path: String) -> Dictionary:`
- L65: `func convert(folder: String) -> void:`
- L81: `static func load_folder(folder: String) -> Dictionary:`

### 지속 상태

- L6: `var result: Dictionary={}`

### 리소스 참조

- L4: `res://scripts/model/research_dataset.gd`

## scripts/model/number_format.gd

SHA-256: `fb4257a60f8211d90a622883b6c71e9a62ca42bd18d79cb522287976be7101bd`

### 함수

- L3: `static func number(value: float, digits: int = 5) -> String:`

## scripts/model/research_dataset.gd

SHA-256: `9e57ae88f4c0234c60145773567fe41c8960b27c218dbd50931c02d9b384ebd7`

### 함수

- L15: `func load_path(path: String) -> String:`
- L22: `static func finite(value: Variant) -> bool:`
- L25: `static func vector_ok(value: Variant) -> bool:`
- L28: `static func metric(s: Dictionary,field: String) -> float:`
- L31: `static func metric_si(s: Dictionary,field: String) -> float:`
- L37: `func load_data(candidate: Dictionary) -> String:`
- L60: `static func validate(c: Dictionary) -> String:`
- L109: `func index_at(time: float) -> int:`
- L113: `func observation_at(time: float) -> Dictionary:`
- L120: `func sample(position: PackedFloat64Array, time: float) -> Dictionary:`
- L123: `func sample_fields(position: PackedFloat64Array, time: float, keys: Array) -> Dictionary:`
- L146: `func vector_at(p: Vector3, time: float, prefix: String) -> Vector3:`
- L151: `func streamline(seed: Vector3,time: float,prefix: String,step_m: float,max_steps: int=240,direction: float=1.0) -> PackedVector3Array:`
- L165: `func pathline(seed: Vector3, start_s: float, end_s: float, max_step_m: float, max_steps: int=256) -> PackedVector3Array:`

### 지속 상태

- L5: `var data: Dictionary={}`
- L6: `var kind: String=""`
- L7: `var metadata: Dictionary={}`
- L8: `var axes: Array=[]`
- L9: `var shape:=Vector3i.ZERO`
- L10: `var times:=PackedFloat64Array()`
- L11: `var rows: Array=[]`
- L12: `var frames: Array=[]`
- L13: `var error: String=""`

## scripts/model/result_context.gd

SHA-256: `8abc34bf9a106bf80376ac84ff857897c3346210dfd91557aab78931b635a690`

### 함수

- L20: `func is_research() -> bool:return shell.research_active and shell.research_player.dataset!=null`
- L21: `func is_mhd() -> bool:return is_research() and shell.research_player.dataset.kind=="mhd"`
- L22: `func is_observation() -> bool:return is_research() and shell.research_player.dataset.kind=="observations"`
- L23: `func radius_m() -> float:return float(shell.research_player.dataset.metadata.radius_m) if is_mhd() else float(shell.sim.config.radius_m)`
- L24: `func requested_time() -> float:return shell.research_player.time if is_research() else shell.sim.on.time_s`
- L25: `func graph_time() -> float:return requested_time() if is_mhd() and shell.research_player.dataset.metadata.time_basis=="steady_state" else display_time()`
- L26: `func time_label() -> String:`
- L30: `func display_time() -> float:`
- L34: `func source_key() -> String:`
- L38: `func title() -> String:`
- L44: `func unavailable(layer: String) -> String:`
- L50: `func available_quantities() -> Array:`
- L56: `func selected_probe() -> PackedFloat64Array:`
- L59: `func sample_at(p: PackedFloat64Array, t: float) -> Dictionary:`
- L68: `func metric_si(sample: Dictionary) -> Variant:`
- L72: `func sample_display() -> Dictionary:`
- L77: `func graph_rows() -> Array:`
- L97: `func capture_camera() -> void:`
- L102: `func apply_camera() -> void:`

### 지속 상태

- L6: `var palette:=Palette.new()`
- L7: `var shell: Control`
- L8: `var quantity: String="b"`
- L9: `var layers: Dictionary={"trajectories":true,"streamlines":true,"magnetic":true,"map":true,"graph":true}`
- L10: `var density: int=32`
- L11: `var probe_m:=PackedFloat64Array([-6.0*6.371e6,0.0,0.0])`
- L12: `var plane: int=2`
- L13: `var offset_r: float=0.0`
- L14: `var center_m:=Vector2.ZERO`
- L15: `var pixels_per_m: float=30.0/6.371e6`
- L16: `var source_revision: String=""`
- L17: `var particle_samples: Array=[]`
- L18: `var particle_signature: String=""`

### 리소스 참조

- L3: `res://scripts/model/result_palette.gd`
- L4: `res://scripts/model/research_dataset.gd`
- L5: `res://scripts/physics/em.gd`

## scripts/model/result_palette.gd

SHA-256: `51f44f7fccfa9abdc1dd512d75a4269b2bf0ea297969b3afc1d8bc0c377019b6`

### 함수

- L7: `func factor(field: String) -> float:`
- L10: `func unit(field: String) -> String:`
- L13: `func set_range(field: String, low: float, high: float, logarithmic: bool) -> bool:`
- L17: `static func fraction(value: float, low: float, high: float, logarithmic: bool) -> float:`
- L21: `static func color(value: float, low: float, high: float, logarithmic: bool, alpha: float=0.9) -> Color:`

### 지속 상태

- L3: `var magnetic_unit: String="nT"`
- L4: `var ranges: Dictionary={"b":{"low":0.0,"high":1e-7,"log":false},"n_m3":{"low":0.0,"high":2e7,"log":false},"speed":{"low":0.0,"high":6e5,"log":false},"p_pa":{"low":0.0,"high":1e-9,"log":false},"j":{"low":0.0,"high":1e-6,"log":false}}`

## scripts/physics/em.gd

SHA-256: `83bee6214d8b753ac678c6912f4416ada2e569626640813f91db003fe6b3f477`

### 함수

- L12: `static func vec(x: float = 0.0, y: float = 0.0, z: float = 0.0) -> PackedFloat64Array:`
- L15: `static func add(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:`
- L18: `static func mul(a: PackedFloat64Array, s: float) -> PackedFloat64Array:`
- L21: `static func dot(a: PackedFloat64Array, b: PackedFloat64Array) -> float:`
- L24: `static func length(a: PackedFloat64Array) -> float:`
- L27: `static func cross(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:`
- L30: `static func direction(angle_deg: float, elevation_deg: float = 0.0) -> PackedFloat64Array:`
- L35: `static func dipole(r: PackedFloat64Array, moment: PackedFloat64Array, radius: float) -> PackedFloat64Array:`
- L43: `static func toroid(r: PackedFloat64Array, axis: PackedFloat64Array, major: float, minor: float, ampere_turns: float) -> PackedFloat64Array:`
- L51: `static func dynamic_pressure(n: float, speed: float) -> float:`
- L54: `static func magnetic_pressure(b: float) -> float:`
- L57: `static func boris_velocity(v: PackedFloat64Array, e: PackedFloat64Array, b: PackedFloat64Array, qm: float, dt: float) -> PackedFloat64Array:`

## scripts/physics/fields.gd

SHA-256: `9c51e8cf05309b05e25e34e32aab66efd8f235e197a960b365d9f3ad3a6cd8ca`

### 함수

- L13: `func _init(c: Dictionary = {}) -> void:`
- L17: `func satellite_position(t: float) -> PackedFloat64Array:`
- L26: `func domain() -> Dictionary:`
- L29: `func storm_arrival(x: float) -> float:`
- L32: `func wind(t: float, x: float = 0.0, y: float = 0.0, shield: bool = true) -> Dictionary:`
- L39: `func _wind_vacuum(t: float, x: float = 0.0) -> Dictionary:`
- L63: `func planet_field(p: PackedFloat64Array) -> PackedFloat64Array:`
- L69: `func satellite_field(p: PackedFloat64Array, t: float) -> PackedFloat64Array:`
- L93: `func magnetic(p: PackedFloat64Array, t: float, shield: bool = true, layer: String = "Combined") -> PackedFloat64Array:`
- L105: `func boundary_length_scale(p: PackedFloat64Array, t: float, shield: bool) -> float:`
- L108: `func estimates(t: float) -> Dictionary:`
- L126: `func satellite_estimate(t: float) -> float:`

### 지속 상태

- L6: `var confinement: RefCounted`
- L7: `var config: Dictionary:`
- L11: `var fixed_domain: Dictionary`

### 리소스 참조

- L2: `res://scripts/physics/em.gd`
- L3: `res://scripts/model/config.gd`
- L4: `res://scripts/physics/solar_source.gd`
- L5: `res://scripts/shield/confined_field.gd`

## scripts/physics/native_accelerator.gd

SHA-256: `d90d0725704d964af330b03fd677277fa1c4be9f0eb5e1bff1f68d0e8628dc50`

### 함수

- L37: `func _init() -> void:`
- L40: `func configure(c: Dictionary,shield: bool) -> void:`
- L65: `func enabled(c: Dictionary) -> bool:`
- L68: `static func pack_batch_particle(target: PackedFloat64Array, offset: int, p: Dictionary, default_birth: float) -> void:`
- L79: `static func unpack_batch_particle(source: PackedFloat64Array, offset: int) -> Dictionary:`
- L94: `func advance_many(c: Dictionary, domain: Dictionary, particles: Variant, injections: Array, attempts: Array, time: float) -> Dictionary:`
- L140: `func advance(c: Dictionary,domain: Dictionary,particles: Array,time: float) -> Array:`

### 지속 상태

- L31: `var kernel: RefCounted`
- L32: `var constants:=PackedFloat64Array()`
- L33: `var sources:=PackedFloat64Array()`
- L34: `var backend_label: String="GDScript Float64"`
- L35: `var multi_kernel_us: int = 0`

### 리소스 참조

- L2: `res://scripts/shield/confined_field.gd`
- L3: `res://scripts/shield/curved_shield_fit.gd`

## scripts/physics/particle_engine.gd

SHA-256: `84529fe2765e54aa4df9e5cebc367d70c22ea7cb7219a06f6ae833c80ed2a281`

### 함수

- L53: `func _init(c: Dictionary, enabled: bool) -> void:`
- L64: `func reset_latitude() -> void:`
- L72: `func latitude_rows() -> Array:`
- L81: `func configure_field() -> void:`
- L89: `func start_measurement(epoch: float) -> void:`
- L111: `func entry_summary() -> Dictionary:`
- L126: `func species_list() -> Array:`
- L131: `func sample_particle(x: float, initial: bool, species: String) -> Dictionary:`
- L154: `func initialize_population() -> void:`
- L166: `static func satellite_hit_fraction(old: PackedFloat64Array, next: PackedFloat64Array, center_old: PackedFloat64Array, center_next: PackedFloat64Array, radius: float) -> float:`
- L179: `func inside_satellite_boundary(point: PackedFloat64Array, epoch: float) -> bool:`
- L186: `func advance_particle(input: Dictionary, dt: float) -> Dictionary:`
- L330: `func residence_limit_s() -> float:`
- L335: `func active_particle_count() -> int:`
- L338: `func flush_batch_particles() -> void:`
- L344: `func accumulate_result(result: Dictionary, epoch: float) -> void:`
- L379: `func step_many(steps: int) -> Dictionary:`
- L413: `func step() -> bool:`
- L486: `func measurement_area(epoch: float) -> float:`
- L490: `func telemetry() -> Dictionary:`
- L500: `func serialized_overflow_samples() -> Array:`
- L508: `func snapshot() -> Dictionary:`
- L519: `func checkpoint() -> Dictionary:`
- L524: `func restore_checkpoint(state: Dictionary) -> void:`
- L531: `func restore(s: Dictionary) -> void:`

### 지속 상태

- L7: `var config: Dictionary`
- L8: `var fields: RefCounted`
- L9: `var shield: bool`
- L10: `var time_s: float = 0.0`
- L11: `var particles: Array = []`
- L12: `var native_batch_particles := PackedFloat64Array()`
- L13: `var native_batch_active := false`
- L14: `var rng := RandomNumberGenerator.new()`
- L15: `var emission_remainder: float = 0.0`
- L16: `var next_id: int = 0`
- L17: `var measured_number: float = 0.0`
- L18: `var measured_energy_j: float = 0.0`
- L19: `var measured_tracers: int = 0`
- L20: `var deflection_sum_deg: float = 0.0`
- L21: `var impacts: int = 0`
- L22: `var satellite_impacts: int = 0`
- L23: `var impact_points: Array = []`
- L24: `var max_gyro_angle: float = 0.0`
- L25: `var last_error: String = ""`
- L26: `var injected_tracers: int = 0`
- L27: `var expired_tracers: int = 0`
- L31: `var overflow_retired: int = 0`
- L32: `var satellite_boundary_overflows: int = 0`
- L33: `var satellite_boundary_unmeasured_overflows: int = 0`
- L34: `var satellite_overflow_samples: Array = []`
- L35: `var active_artificial_field: bool = false`
- L36: `var measurement_epoch_s: float = 0.0`
- L37: `var measured_number_sq: float = 0.0`
- L38: `var measured_energy_sq: float = 0.0`
- L39: `var measured_area_time: float = 0.0`
- L40: `var accelerator:=preload("res://scripts/physics/native_accelerator.gd").new()`
- L42: `var latitude_number:=PackedFloat64Array()`
- L43: `var latitude_energy:=PackedFloat64Array()`
- L44: `var latitude_samples:=PackedInt32Array()`
- L45: `var entry_exposure_weight: float = 0.0`
- L46: `var entry_exposure_tracers: int = 0`
- L47: `var entry_shell_weight: float = 0.0`
- L48: `var entry_events: Array = []`
- L49: `var pressure_probe_number: float = 0.0`
- L50: `var pressure_probe_momentum: float = 0.0`
- L51: `var pressure_probe_crossings: int = 0`

### 리소스 참조

- L3: `res://scripts/physics/em.gd`
- L4: `res://scripts/physics/fields.gd`
- L5: `res://scripts/physics/solar_source.gd`
- L6: `res://scripts/shield/confined_field.gd`
- L40: `res://scripts/physics/native_accelerator.gd`

## scripts/physics/solar_source.gd

SHA-256: `232bfdf8bc4e4bc39bd1ae1dbd238160a3f850148e582cd04fbbdcac2221aeec`

### 함수

- L6: `static func enabled(c: Dictionary) -> bool:`
- L9: `static func flight_distance(c: Dictionary, local_x_m: float = 0.0) -> float:`
- L12: `static func quiet_arrival(c: Dictionary, local_x_m: float = 0.0) -> float:`
- L15: `static func storm_arrival(c: Dictionary, local_x_m: float = 0.0) -> float:`
- L19: `static func first_arrival(c: Dictionary, inlet_x_m: float) -> float:`
- L27: `static func next_inflow(c: Dictionary, now_s: float, inlet_x_m: float) -> float:`
- L42: `static func remaining(c: Dictionary, t: float, inlet_x_m: float) -> float:`

### 리소스 참조

- L4: `res://scripts/physics/em.gd`

## scripts/shield/cell_job.gd

SHA-256: `bfae59509f0c6835718a34f87d6723a932f1f9252f5a90c4e9a2b920b3afdaf2`

### 함수

- L13: `static func surface_flux(latitude_rows: Array, radius_m: float, seconds: float) -> Dictionary:`
- L20: `func run() -> void:`
- L29: `static func run_reliable(c: Dictionary, window: Dictionary, cancel_flag: RefCounted, attempt: Callable = Callable()) -> Dictionary:`
- L53: `static func run_cell(c: Dictionary, timing: Dictionary, flag: RefCounted) -> Dictionary:`

### 지속 상태

- L6: `var config: Dictionary`
- L7: `var timing: Dictionary`
- L8: `var meta: Dictionary`
- L9: `var flag: RefCounted`
- L10: `var result: Dictionary = {}`

### 리소스 참조

- L3: `res://scripts/controller/simulation.gd`
- L4: `res://scripts/shield/shadow_pressure.gd`
- L5: `res://scripts/shield/trapped_validation.gd`

## scripts/shield/chart.gd

SHA-256: `9b91d5400f37a46f5ba1b6ca29d91e0ff3eb705ce84f28df21a025abed4318a3`

### 함수

- L16: `func _ready() -> void:`
- L21: `func set_data(values: Array, lines: Array = []) -> void:`
- L26: `func _valid(p: Vector2) -> bool:`
- L29: `func _transform(p: Vector2) -> Vector2:`
- L32: `func _screen(p: Vector2) -> Vector2:`
- L36: `func _range() -> bool:`
- L64: `func _ticks(axis: int) -> Array:`
- L81: `func _label(at: Vector2, value: String, color: Color = INK, font_size: int = 11) -> void:`
- L84: `func _draw() -> void:`
- L143: `func _gui_input(event: InputEvent) -> void:`

### 지속 상태

- L4: `var series: Array = []`
- L5: `var references: Array = []`
- L6: `var log_x: bool = false`
- L7: `var log_y: bool = false`
- L8: `var x_title: String = ""`
- L9: `var y_title: String = ""`
- L10: `var empty_text: String = "측정값을 기다리는 중"`
- L11: `var _bounds := Rect2(0, 0, 1, 1)`
- L12: `var _plot := Rect2()`

### 리소스 참조

- L2: `res://scripts/shield/format.gd`

## scripts/shield/checkpoint_store.gd

SHA-256: `99e76bb53f79ac275c718d6b3678acc74ae4c890208ff27dd2a76b3b03c57959`

### 함수

- L15: `static func fingerprints() -> Dictionary:`
- L25: `static func new_base() -> String:`
- L28: `static func write(base: String, sequence: int, spec: Dictionary, results: Array, total: int, elapsed_s: float, status: String, hashes: Dictionary) -> Dictionary:`
- L46: `static func read(path: String, hashes: Dictionary) -> Dictionary:`
- L63: `static func latest(directory: String = "") -> String:`
- L73: `static func log_line(base: String, message: String) -> String:`

### 리소스 참조

- L4: `res://scripts/controller/data_io.gd`
- L7: `res://project.godot`
- L7: `res://scripts/model/config.gd`
- L7: `res://scripts/controller/simulation.gd`
- L7: `res://scripts/controller/data_io.gd`
- L7: `res://scripts/physics/em.gd`
- L7: `res://scripts/physics/fields.gd`
- L8: `res://scripts/physics/solar_source.gd`
- L8: `res://scripts/physics/particle_engine.gd`
- L8: `res://scripts/physics/native_accelerator.gd`
- L9: `res://scripts/shield/confined_field.gd`
- L9: `res://scripts/shield/curved_shield_fit.gd`
- L9: `res://scripts/shield/scaling.gd`
- L10: `res://scripts/shield/experiment.gd`
- L10: `res://scripts/shield/cell_job.gd`
- L10: `res://scripts/shield/shadow_pressure.gd`
- L11: `res://scripts/shield/trapped_validation.gd`
- L11: `res://scripts/shield/checkpoint_store.gd`
- L11: `res://scripts/shield/omni_storm.gd`
- L11: `res://scripts/shield/shield_lab.gd`
- L11: `res://scripts/shield/shield_view.gd`
- L11: `res://scripts/shield/chart.gd`
- L11: `res://scripts/shield/graph_export.gd`
- L11: `res://scripts/shield/report_bundle.gd`
- L12: `res://native/kernel_model.h`
- L12: `res://native/kernel_source.h`
- L12: `res://native/batch_kernel.h`
- L12: `res://native/accelerator.c`
- L12: `res://native/bin/solar_wind.dll`
- L13: `res://assets/research/shield-curved-projector.json`
- L13: `res://assets/research/omni-event.json`
- L13: `res://assets/research/shield-performance-calibration.json`

## scripts/shield/confined_field.gd

SHA-256: `c0cca900d0a1f41e43c36c53f63d2e455d24fc370c74aa18add832062a59173c`

### 함수

- L20: `func _init(settings: Dictionary) -> void:`
- L48: `static func pressure(config: Dictionary, storm: bool = false) -> float:`
- L60: `static func quiet_planet_radius(config: Dictionary) -> float:`
- L66: `static func source_sum(sources: Array, p: PackedFloat64Array) -> PackedFloat64Array:`
- L71: `static func balance_radius(sources: Array, radius: float, p: float) -> float:`
- L88: `func satellite_position(t: float) -> PackedFloat64Array:`
- L95: `func phase(t: float, origin_x: float, radii: PackedFloat64Array) -> int:`
- L102: `func radii_at(t: float) -> PackedFloat64Array:`
- L106: `static func boundary_radius(p: PackedFloat64Array, r0: float, offset: float = 0.0) -> float:`
- L113: `static func contains(p: PackedFloat64Array, r0: float, offset: float = 0.0) -> bool:`
- L116: `func nested(sat: PackedFloat64Array, radii: PackedFloat64Array) -> bool:`
- L119: `func inside(p: PackedFloat64Array, t: float, shield: bool) -> bool:`
- L124: `static func image_sum(sources: Array, p: PackedFloat64Array, center: PackedFloat64Array, r0: float) -> PackedFloat64Array:`
- L127: `func magnetic(p: PackedFloat64Array, t: float, shield: bool, imf: PackedFloat64Array, layer: String) -> PackedFloat64Array:`
- L149: `func length_scale(p: PackedFloat64Array, t: float, shield: bool) -> float:`
- L166: `static func exposure_geometry(r0: float, offset: float) -> Dictionary:`
- L179: `func exposure(t: float) -> Dictionary:`
- L186: `func exposure_value(p: PackedFloat64Array, t: float) -> float:`
- L191: `func crossing_fraction(a: PackedFloat64Array, b: PackedFloat64Array, t: float, h: float) -> float:`
- L203: `func boundary_crossing_fraction(a: PackedFloat64Array, b: PackedFloat64Array, t: float, h: float) -> float:`
- L218: `static func boundary_normal(p: PackedFloat64Array) -> PackedFloat64Array:`

### 지속 상태

- L10: `var c: Dictionary`
- L11: `var planet_r0 := PackedFloat64Array()`
- L12: `var satellite_r0 := PackedFloat64Array()`
- L13: `var planet_sources: Array = []`
- L14: `var satellite_sources: Array = []`
- L15: `var planet_images: Array = []`
- L16: `var satellite_images: Array = []`
- L17: `var inlet_x: float`
- L18: `var exposure_cache: Dictionary = {}`

### 리소스 참조

- L4: `res://scripts/physics/em.gd`
- L5: `res://scripts/model/config.gd`
- L6: `res://scripts/physics/solar_source.gd`
- L7: `res://scripts/shield/curved_shield_fit.gd`

## scripts/shield/curved_shield_fit.gd

SHA-256: `fe25de3b201d7e16183324b8819856e964905ed9f0ba93857e102d4da99e6739`

### 함수

- L15: `static func _load_table() -> Dictionary:`
- L22: `static func table() -> Dictionary:`
- L25: `static func coefficients(sources: Array, r0: float) -> PackedFloat64Array:`
- L60: `static func field(p: PackedFloat64Array, center: PackedFloat64Array, r0: float, moments: PackedFloat64Array) -> PackedFloat64Array:`
- L72: `static func clock_factor(c: Dictionary, storm: bool) -> float:`
- L82: `static func reconnection_coefficients(sources: Array, r0: float, closed: PackedFloat64Array, factor: float) -> PackedFloat64Array:`

### 지속 상태

- L13: `static var _table: Dictionary = _load_table()`

### 리소스 참조

- L5: `res://scripts/physics/em.gd`
- L9: `res://assets/research/shield-curved-projector.json`

## scripts/shield/entry_assessment.gd

SHA-256: `4e92373a9295c424796281aaa5617bf2aa5cf35d2dfcfc09222656e18a63ffad`

### 함수

- L5: `static func assess(north: Dictionary, south: Dictionary) -> Dictionary:`

## scripts/shield/experiment.gd

SHA-256: `36cf919776d810530b454134c7f6278c86ad89584dc04963c4b990c7b3acce8b`

### 함수

- L47: `static func cell_config(base: Dictionary, geometry: String, distance_m: float, level: String, moment: float, seed: int, gate_halfheight_r: float, tracers: int, as_experiment: bool = true) -> Dictionary:`
- L110: `static func timing_for(c: Dictionary, target_crossings: int) -> Dictionary:`
- L127: `func build_cells(s: Dictionary) -> Array:`
- L160: `static func excluded(s: Dictionary, geometry: String, distance: float, level: String) -> bool:`
- L165: `static func is_preview(s: Dictionary) -> bool:`
- L169: `static func sample_label(s: Dictionary) -> String:`
- L174: `static func calibrated_cost() -> float:`
- L182: `func estimate(s: Dictionary, microseconds_per_particle_step: float = -1.0) -> Dictionary:`
- L195: `func start(s: Dictionary) -> String:`
- L224: `func resume(path: String = "") -> String:`
- L256: `func _emit_finished() -> void:`
- L259: `func _save_checkpoint(status: String) -> bool:`
- L267: `func _log_checkpoint(message: String) -> void:`
- L271: `func cancel() -> void:`
- L274: `func _process(_delta: float) -> void:`
- L308: `func _exit_tree() -> void:`
- L312: `func elapsed_s() -> float:`
- L315: `func eta_remaining_s() -> float:`
- L321: `static func t95(df: int) -> float:`
- L324: `static func counting_interval(eta: float, off: int, on: int) -> Dictionary:`
- L330: `static func group_id(row: Dictionary, with_moment: bool = true) -> String:`
- L335: `static func aggregate(rows: Array, key: String = "eta_particle_pct") -> Array:`
- L384: `static func minimum_moments(agg: Array, target_pct: float) -> Array:`
- L419: `func export_results(target_pct: float) -> Dictionary:`

### 지속 상태

- L26: `var spec: Dictionary = {}`
- L27: `var queue: Array = []`
- L28: `var running: Array = []`
- L29: `var results: Array = []`
- L30: `var total: int = 0`
- L31: `var active: bool = false`
- L32: `var flag := Flag.new()`
- L33: `var started_ms: int = 0`
- L34: `var last_error: String = ""`
- L35: `var workers: int = clampi(OS.get_processor_count() - 2, 1, 8)`
- L36: `var measured_us_per_step: float = calibrated_cost()`
- L37: `var checkpoint_base: String = ""`
- L38: `var checkpoint_path: String = ""`
- L39: `var checkpoint_sequence: int = 0`
- L40: `var checkpoint_every: int = 5`
- L41: `var checkpoint_hashes: Dictionary = {}`
- L42: `var checkpoint_error: String = ""`
- L43: `var elapsed_before_s: float = 0.0`
- L44: `var finished_elapsed_s: float = -1.0`
- L45: `var heartbeat_ms: int = 0`

### 리소스 참조

- L4: `res://scripts/model/config.gd`
- L5: `res://scripts/shield/scaling.gd`
- L6: `res://scripts/controller/data_io.gd`
- L7: `res://scripts/shield/cell_job.gd`
- L8: `res://scripts/physics/em.gd`
- L9: `res://scripts/shield/confined_field.gd`
- L10: `res://scripts/shield/omni_storm.gd`
- L11: `res://scripts/shield/checkpoint_store.gd`
- L175: `res://assets/research/shield-performance-calibration.json`
- L177: `res://native/bin/solar_wind.dll`

## scripts/shield/format.gd

SHA-256: `242a51c2b70ae8d290bed3dd674f3bd9bd6eca18ec0730f3a5e536d0977056b8`

### 함수

- L3: `static func number(value: float, significant: int = 4) -> String:`

## scripts/shield/graph_export.gd

SHA-256: `94813337a37a74f56330dd90709ff4601a6d7a2dcb7a2637f5241ecbd7958dc0`

### 함수

- L9: `static func save_csv(chart: Control, path: String) -> String:`
- L22: `static func _value(value: Variant) -> String:`
- L25: `static func _line(image: Image, a: Vector2, b: Vector2, color: Color, width: int = 1, dashed: bool = false) -> void:`
- L41: `static func _circle(image: Image, center: Vector2, radius: int, color: Color) -> void:`
- L47: `static func _text(image: Image, text: String, x: int, baseline: int, size: int, color: Color, right: int, font: Font) -> void:`
- L70: `static func _screen(chart: Control, p: Vector2, plot: Rect2) -> Vector2:`
- L75: `static func save_png(chart: Control, path: String) -> String:`

### 리소스 참조

- L4: `res://scripts/ui/language.gd`

## scripts/shield/lab_runner.gd

SHA-256: `8c5c4b8975c56b2f72ff20ebf35ce5c2ea3af95a1e948103e674e7647fbf0c4f`

### 함수

- L22: `func configure(c: Dictionary) -> String:`
- L33: `func _process(delta: float) -> void:`
- L42: `func _advance(target: float, single: bool) -> void:`
- L55: `func finish_task() -> void:`
- L66: `func set_playing(value: bool) -> void:`
- L72: `func step_once() -> void:`
- L77: `func apply_satellite(patch: Dictionary) -> String:`
- L97: `func export_run() -> Dictionary:`
- L107: `func _particles(engine: RefCounted) -> Array:`
- L113: `func _publish() -> void:`
- L122: `func _exit_tree() -> void:`

### 지속 상태

- L10: `var sim: RefCounted`
- L11: `var frame: Dictionary = {}`
- L12: `var playing: bool = false`
- L13: `var speed: float = 100.0`
- L14: `var task_id: int = -1`
- L15: `var last_job_ms: float = 0.0`
- L16: `var origin_s: float = 0.0`
- L17: `var _job_ms: float = 0.0`
- L18: `var _advanced_s: float = 0.0`
- L19: `var _debt_s: float = 0.0`
- L20: `var _dt_s: float = 0.5`

### 리소스 참조

- L3: `res://scripts/controller/simulation.gd`
- L4: `res://scripts/model/config.gd`
- L5: `res://scripts/physics/em.gd`
- L6: `res://scripts/controller/data_io.gd`
- L7: `res://scripts/shield/experiment.gd`

## scripts/shield/omni_storm.gd

SHA-256: `11131916cc45c46dddf96ffcfb3c6eac5984ce0f952074dd634a12e357dffb70`

### 함수

- L10: `static func _read_rows() -> Array:`
- L20: `static func valid_rows() -> Array:`
- L23: `static func dynamic_pressure(row: Dictionary) -> float:`
- L26: `static func peak(rows: Array) -> Dictionary:`
- L32: `static func representatives(rows: Array) -> Array:`
- L50: `static func select_times(rows: Array, times: Array) -> Dictionary:`
- L59: `static func apply_row(config: Dictionary, row: Dictionary) -> Dictionary:`
- L78: `static func shue_1998_rp(row: Dictionary) -> float:`

### 지속 상태

- L8: `static var _rows: Array = _read_rows()`

### 리소스 참조

- L4: `res://scripts/controller/data_io.gd`
- L5: `res://scripts/physics/em.gd`
- L6: `res://assets/research/omni-event.json`

## scripts/shield/reference_report.gd

SHA-256: `f02efce801647806c57cc6bfda35ed37850baf5fe94b499035b7ea62a2823c4c`

### 함수

- L7: `func _initialize() -> void: run.call_deferred()`
- L8: `func run() -> void:`
- L61: `static func analytical_grid(spec: Dictionary) -> Array:`

### 리소스 참조

- L3: `res://scripts/shield/reference_run.gd`
- L4: `res://scripts/shield/experiment.gd`
- L5: `res://scripts/shield/scaling.gd`
- L6: `res://scripts/controller/data_io.gd`

## scripts/shield/reference_run.gd

SHA-256: `cea82d905d920cccad64fee8fb680f57381b4478593fb77f57d9cf4deca8da23`

### 함수

- L14: `static func code_fingerprints() -> Dictionary:`
- L20: `func _initialize() -> void: run.call_deferred()`
- L22: `static func reference_spec(points: int = 8) -> Dictionary:`
- L29: `func make_plan() -> Dictionary:`
- L43: `func run() -> void:`
- L89: `static func cell_key(row: Dictionary) -> String:`
- L92: `static func restore_numbers(row: Dictionary) -> Dictionary:`
- L98: `func elapsed_s() -> float:`
- L104: `static func read_checkpoint() -> Dictionary:`
- L113: `static func write_checkpoint(data: Dictionary) -> String:`
- L123: `func save_progress() -> void:`

### 지속 상태

- L8: `var experiment: Node`
- L9: `var last_export_ms: int = 0`
- L10: `var started_ms: int`
- L11: `var prior_elapsed: float = 0`
- L12: `var plan: Dictionary`

### 리소스 참조

- L3: `res://scripts/model/config.gd`
- L4: `res://scripts/shield/experiment.gd`
- L5: `res://scripts/controller/data_io.gd`
- L7: `res://docs/validation/shield-reference/`

## scripts/shield/report_bundle.gd

SHA-256: `f3ac99632a7dbaaeb918a964595e81998f1b1422e83b7f41dc96674fe65253ca`

### 함수

- L7: `static func escape(value: Variant) -> String:`
- L10: `static func number(value: Variant) -> String:`
- L14: `static func save(runner: Node, charts: Dictionary, target_pct: float) -> Dictionary:`

### 리소스 참조

- L2: `res://scripts/shield/experiment.gd`
- L3: `res://scripts/shield/graph_export.gd`
- L4: `res://scripts/controller/data_io.gd`
- L5: `res://scripts/shield/format.gd`

## scripts/shield/scaling.gd

SHA-256: `155c09fccf7d857281449397e372823febe9413e2927b6266222dfb3b8e5e1b5`

### 함수

- L14: `static func upstream(c: Dictionary) -> Dictionary:`
- L31: `static func balance_field(pressure_pa: float) -> float:`
- L34: `static func satellite_config(c: Dictionary, moment_scale: float) -> Dictionary:`
- L50: `static func sunward_field(c: Dictionary, r: float) -> float:`
- L59: `static func bubble_radius(c: Dictionary, pressure_pa: float) -> float:`
- L83: `static func required_moment(c: Dictionary, radius_m: float, pressure_pa: float) -> float:`
- L94: `static func reference_moment(c: Dictionary) -> float:`
- L104: `static func planet_standoff(c: Dictionary, pressure_pa: float) -> float:`
- L122: `static func bow_shock(c: Dictionary, w: Dictionary, magnetopause_m: float) -> float:`
- L129: `static func refill_slope(w: Dictionary) -> float:`
- L133: `static func required_radius(w: Dictionary, protected_half_width_m: float, distance_m: float) -> float:`
- L136: `static func shadow(c: Dictionary, w: Dictionary, bubble_m: float, distance_m: float) -> Dictionary:`
- L142: `static func summary(c: Dictionary, protected_half_width_m: float) -> Dictionary:`
- L160: `static func requirement_curve(c: Dictionary, protected_half_width_m: float, d_min: float, d_max: float, count: int = 40) -> PackedVector2Array:`
- L170: `static func ion_inertial_length(w: Dictionary, c: Dictionary) -> float:`
- L174: `static func gyroradius(c: Dictionary, speed: float, b: float) -> float:`
- L178: `static func regime(c: Dictionary, w: Dictionary, bubble_m: float, pressure_pa: float, distance_m: float, planet_mp_m: float) -> Dictionary:`

### 리소스 참조

- L5: `res://scripts/physics/em.gd`
- L6: `res://scripts/physics/fields.gd`

## scripts/shield/shadow_pressure.gd

SHA-256: `b9783b489ed2fc3fa2e0527950c0eba173d67ea8c06aab61fce6bbd0169862fe`

### 함수

- L11: `static func effective_pressure(c: Dictionary, row: Dictionary) -> Dictionary:`
- L25: `static func standoff(c: Dictionary, pressure_pa: float) -> float:`
- L33: `static func entry_metrics(off_entry: Dictionary, on_entry: Dictionary) -> Dictionary:`
- L57: `static func probe(c: Dictionary, planet_r0: float) -> Dictionary:`
- L88: `static func run(c: Dictionary, timing: Dictionary, flag: RefCounted, attempt: Callable) -> Dictionary:`

### 리소스 참조

- L4: `res://scripts/physics/em.gd`
- L5: `res://scripts/model/config.gd`
- L6: `res://scripts/shield/confined_field.gd`
- L7: `res://scripts/shield/scaling.gd`

## scripts/shield/shield_lab.gd

SHA-256: `2f0e9808b78d74bc6b6adde43f0c38f7d98ebec656f806e16663cfbde2a81fe8`

### 함수

- L96: `func _ready() -> void:`
- L122: `func _theme() -> void:`
- L142: `func _label(parent: Node, text: String, font_size: int = 13, wrap: bool = true) -> Label:`
- L149: `func _button(parent: Node, text: String, action: Callable) -> Button:`
- L154: `func _graph_controls(parent: Node, chart: Control, name: String) -> void:`
- L159: `func _export_graph(chart: Control, name: String, png: bool) -> void:`
- L164: `func _section(parent: Node, title: String) -> VBoxContainer:`
- L173: `func _scroll(parent: Node, title: String = "") -> VBoxContainer:`
- L182: `func _number(parent: Node, title: String, key: String, minimum: float, maximum: float, step: float, value: float, factor: float = 1.0, logarithmic: bool = false, live: bool = false) -> SpinBox:`
- L201: `func _build() -> void:`
- L250: `func _build_inputs(parent: VBoxContainer) -> void:`
- L336: `func _build_results(parent: VBoxContainer) -> void:`
- L362: `func _exp_number(parent: Node, label: String, key: String, low: float, high: float, step: float, value: float) -> SpinBox:`
- L370: `func _build_experiment(parent: VBoxContainer) -> void:`
- L457: `func _responsive() -> void:`
- L462: `func _moment_input(_value: float) -> void:`
- L467: `func _sync_moment() -> void:`
- L475: `func _sync_inputs() -> void:`
- L510: `func set_parameter(key: String, value: Variant, live: bool = false) -> void:`
- L545: `func select_planet(index: int) -> void:`
- L560: `func _prepared(c: Dictionary) -> Dictionary:`
- L564: `func select_preset(index: int) -> void:`
- L575: `func select_experiment_preset(kind: int) -> void:`
- L602: `func reset_simulation() -> void:`
- L615: `func toggle_play() -> void:`
- L620: `func _update_theory() -> void:`
- L661: `static func _fmt(value: float) -> String:`
- L664: `static func _level_label(level: String) -> String:`
- L667: `static func _interval(eta: float, off: int, on: int) -> String:`
- L672: `func _published() -> void:`
- L704: `func _update_entry_events(off: Array, on: Array) -> void:`
- L715: `func _update_probe() -> void:`
- L721: `func experiment_spec() -> Dictionary:`
- L753: `func _metric_key(base: Dictionary) -> String:`
- L757: `func set_statistics_preview(value: bool) -> void:`
- L763: `func _update_estimate() -> void:`
- L773: `static func _duration(seconds: float) -> String:`
- L777: `func start_experiment(override_spec: Dictionary = {}) -> String:`
- L790: `func resume_experiment(path: String = "") -> String:`
- L801: `func _restore_experiment_controls(saved: Dictionary) -> void:`
- L818: `func _experiment_updated() -> void:`
- L857: `func load_comparisons(paths: Array) -> void:`
- L866: `static func _plot_usable(row: Dictionary) -> bool:`
- L870: `func _refresh_comparisons() -> int:`
- L901: `func _sync_experiment_panels() -> void:`
- L907: `func _update_experiment_panels() -> void:`
- L955: `func _update_surface_latitudes(latest: Dictionary) -> void:`
- L977: `func _update_storm_chart() -> void:`
- L1009: `func _experiment_finished() -> void:`
- L1013: `func export_experiment() -> void:`
- L1019: `func export_results() -> void:`
- L1023: `func save_settings() -> void:`
- L1027: `func load_settings() -> void:`
- L1036: `func _message(message: String) -> void:`
- L1040: `func _process(delta: float) -> void:`
- L1050: `func _unhandled_key_input(event: InputEvent) -> void:`

### 지속 상태

- L18: `var config: Dictionary`
- L19: `var theory: Dictionary = {}`
- L20: `var runner: Node`
- L21: `var experiment: Node`
- L22: `var view: Control`
- L23: `var inputs: Dictionary = {}`
- L24: `var experiment_inputs: Dictionary = {}`
- L25: `var geometry_checks: Dictionary = {}`
- L26: `var level_checks: Dictionary = {}`
- L27: `var preset: OptionButton`
- L28: `var wind_option: OptionButton`
- L29: `var geometry_option: OptionButton`
- L30: `var planet_option: OptionButton`
- L31: `var metric_option: OptionButton`
- L32: `var model_option: OptionButton`
- L33: `var reconnection_option: OptionButton`
- L34: `var measurement_option: OptionButton`
- L35: `var both_models: CheckBox`
- L36: `var quick_preview: CheckBox`
- L37: `var sample_label: Label`
- L38: `var result_sample_label: Label`
- L39: `var play_button: Button`
- L40: `var time_label: Label`
- L41: `var status_label: Label`
- L42: `var backend_label: Label`
- L43: `var pressure_label: Label`
- L44: `var planet_warning: Label`
- L45: `var regime_title: Label`
- L46: `var regime_values: Label`
- L47: `var regime_detail: Label`
- L48: `var eta_label: Label`
- L49: `var live_detail: Label`
- L50: `var entry_events_tree: Tree`
- L51: `var entry_events_signature: int = 0`
- L52: `var probe_label: Label`
- L53: `var theory_detail: Label`
- L54: `var estimate_label: Label`
- L55: `var progress_label: Label`
- L56: `var progress_bar: ProgressBar`
- L57: `var minima: Tree`
- L58: `var live_chart: Control`
- L59: `var theory_chart: Control`
- L60: `var experiment_chart: Control`
- L61: `var checkpoint_input: LineEdit`
- L62: `var experiment_kind: int = 0`
- L63: `var comparison_dialog: FileDialog`
- L64: `var comparison_paths: Array = []`
- L65: `var comparison_curves: Array = []`
- L66: `var comparison_omitted: int = 0`
- L67: `var experiment_chart_warning: Label`
- L68: `var storm_chart: Control`
- L69: `var storm_detail: Label`
- L70: `var experiment1_panel: VBoxContainer`
- L71: `var experiment2_panel: VBoxContainer`
- L72: `var standoff_chart: Control`
- L73: `var entry_regions_chart: Control`
- L74: `var surface_latitude_chart: Control`
- L75: `var earth_detail: Label`
- L76: `var entry_regions_detail: Label`
- L77: `var surface_latitude_detail: Label`
- L78: `var storm_series_check: CheckBox`
- L79: `var storm_times: LineEdit`
- L80: `var distance_list: LineEdit`
- L81: `var include_geo: CheckBox`
- L82: `var include_l1: CheckBox`
- L83: `var settings_path: LineEdit`
- L84: `var coefficient: SpinBox`
- L85: `var exponent: SpinBox`
- L86: `var moment_slider: HSlider`
- L87: `var tabs: TabContainer`
- L88: `var left_scroll: ScrollContainer`
- L89: `var right_panel: VBoxContainer`
- L90: `var _debounce: Timer`
- L91: `var _sync: bool = false`
- L92: `var _history: Array = []`
- L93: `var _last_sample: float = -1.0`
- L94: `var _status_clock: float = 0.0`

### 리소스 참조

- L2: `res://scripts/model/config.gd`
- L3: `res://scripts/shield/scaling.gd`
- L4: `res://scripts/shield/experiment.gd`
- L5: `res://scripts/shield/lab_runner.gd`
- L6: `res://scripts/shield/shield_view.gd`
- L7: `res://scripts/shield/chart.gd`
- L8: `res://scripts/controller/data_io.gd`
- L9: `res://scripts/ui/language.gd`
- L10: `res://scripts/shield/format.gd`
- L11: `res://scripts/shield/confined_field.gd`
- L12: `res://scripts/shield/omni_storm.gd`
- L13: `res://scripts/shield/graph_export.gd`
- L14: `res://scripts/shield/report_bundle.gd`
- L98: `res://scenes/main.tscn`

## scripts/shield/shield_view.gd

SHA-256: `9c770321414bffe8139c1bfb55eaf3000fbf8beb3e14e23e8ba3054e832d0d7b`

### 함수

- L61: `func _ready() -> void:`
- L68: `func set_config(c: Dictionary, values: Dictionary) -> void:`
- L73: `func set_frame(value: Dictionary) -> void:`
- L89: `func set_layer(key: String, enabled: bool) -> void:`
- L94: `func _invalidate() -> void:`
- L101: `func _process(_delta: float) -> void:`
- L126: `func _exit_tree() -> void:`
- L129: `func world_to_screen(p: Vector2) -> Vector2:`
- L133: `func screen_to_world(p: Vector2) -> Vector2:`
- L137: `func focus_all() -> void:`
- L145: `func focus_planet() -> void:`
- L150: `func focus_satellite() -> void:`
- L157: `func rotate_camera(amount: float) -> void:`
- L161: `func _gui_input(event: InputEvent) -> void:`
- L182: `func _text(at: Vector2, value: String, color: Color = Color("a4b8d2"), font_size: int = 12) -> void:`
- L185: `func _world_line(a: Vector2, b: Vector2, color: Color, dashed: bool = false) -> void:`
- L189: `func _ring(origin: Vector2, radius: float, color: Color) -> void:`
- L195: `func _draw_grid() -> void:`
- L213: `func _draw() -> void:`
- L293: `func observation_values() -> Dictionary:`

### 지속 상태

- L8: `var config: Dictionary = {}`
- L9: `var summary: Dictionary = {}`
- L10: `var frame: Dictionary = {}`
- L11: `var layers := {"map": true, "lines": true, "particles": true, "tails": true, "off": true, "impacts": true, "gate": true, "bubble": true, "shadow": true, "magnetopause": true, "grid": true, "axis": true}`
- L12: `var center := Vector2(-5, 0)`
- L13: `var pixels_per_r: float = 25.0`
- L14: `var camera_angle: float = 0.0`
- L15: `var observation := Vector2(-1.1, 0)`
- L16: `var trails: Dictionary = {}`
- L17: `var _last_time: float = -1.0`
- L18: `var _revision: int = 0`
- L19: `var _dirty: bool = true`
- L20: `var _field_task: int = -1`
- L21: `var _field_job: RefCounted`
- L22: `var _map: Texture2D`
- L23: `var _vertices := PackedVector3Array()`
- L24: `var _dragging: bool = false`

### 리소스 참조

- L2: `res://scripts/physics/em.gd`
- L3: `res://scripts/physics/fields.gd`
- L4: `res://scripts/view/field_geometry.gd`
- L5: `res://scripts/shield/format.gd`
- L6: `res://scripts/ui/language.gd`

## scripts/shield/trapped_validation.gd

SHA-256: `1461df47ab3a4cd061c9311ebcf75d2d72051e67d5244b27466f60a14134f4d0`

### 함수

- L8: `static func assess(total: int, completed: int, reached: int) -> Dictionary:`
- L21: `static func trace(c: Dictionary, samples: Array, flag: RefCounted, wall_limit_s: float = 60.0) -> Dictionary:`

### 리소스 참조

- L4: `res://scripts/physics/particle_engine.gd`

## scripts/shield/validate_fidelity.gd

SHA-256: `9a6587d22fe260b3fe04e125ca94afe75ab0c8783ce60e6c8ffce7ec411c2c26`

### 함수

- L11: `func _initialize() -> void: run.call_deferred()`
- L13: `func run() -> void:`
- L19: `func omni() -> void:`
- L45: `func lunar() -> void:`
- L73: `func lunar_beams() -> void:`

### 리소스 참조

- L3: `res://scripts/model/config.gd`
- L4: `res://scripts/physics/em.gd`
- L5: `res://scripts/shield/confined_field.gd`
- L6: `res://scripts/shield/scaling.gd`
- L7: `res://scripts/physics/particle_engine.gd`
- L8: `res://scripts/shield/cell_job.gd`
- L9: `res://scripts/controller/data_io.gd`
- L20: `res://assets/research/omni-event.json`
- L42: `res://docs/validation/shield-omni-20150317.json`
- L70: `res://docs/validation/shield-lunar.json`
- L74: `res://docs/validation/shield-lunar.json`
- L95: `res://docs/validation/shield-lunar-beams.json`

## scripts/ui/coupled_controls.gd

SHA-256: `08177fc1bae9c1d7718b213da5f60127511b32d369b081e0873a38dea3356062`

### 함수

- L33: `func _ready() -> void:`
- L105: `func build_event_comparison() -> void:`
- L123: `func show_event_comparison(path: String) -> void:`
- L131: `func clear_event_comparison(issue: String,detail: String="") -> void:`
- L135: `func update_driver_statistics() -> void:`
- L143: `func refresh_case() -> void:`
- L153: `func open_event_case() -> void:`
- L159: `func update_statistics() -> void:`
- L165: `func open_matched_case() -> void:`
- L173: `func open_pressure_case() -> void:`
- L176: `func queue_saved(path: String) -> void:`
- L184: `func begin_load(path: String) -> void:`
- L190: `func publish_dataset(dataset: RefCounted) -> void:`
- L202: `func export_comparison() -> void:`
- L209: `func _process(delta: float) -> void:`
- L225: `func _exit_tree() -> void:`

### 지속 상태

- L4: `var observed_case:=EventCase.new()`
- L5: `var case_options: OptionButton`
- L6: `var case_description: Label`
- L7: `var event_result_path: String=""`
- L8: `var shell: Control`
- L9: `var event:=Event.new()`
- L10: `var plot: Control`
- L11: `var stats: Label`
- L12: `var source: Label`
- L13: `var job: Node`
- L14: `var job_status: Label`
- L15: `var start_button: Button`
- L16: `var cancel_button: Button`
- L17: `var log_label: Label`
- L18: `var log_clock: float=0`
- L19: `var load_task: int=-1`
- L20: `var load_job: RefCounted`
- L21: `var load_revision: int=-1`
- L22: `var queued_load_path: String=""`
- L23: `var queued_load_revision: int=-1`
- L24: `var compute_revision: int=-1`
- L25: `var completed_dataset: RefCounted`
- L26: `var completed_path: String=""`
- L27: `var open_completed_button: Button`
- L28: `var driver_event:=Event.new()`
- L29: `var driver_plot: Control`
- L30: `var driver_stats: Label`
- L31: `var driver_source: Label`

### 리소스 참조

- L2: `res://scripts/model/matched_event.gd`
- L3: `res://scripts/model/event_mhd_case.gd`
- L39: `res://assets/research/matched-20230424.json`
- L41: `res://scripts/view/matched_event_plot.gd`
- L55: `res://scripts/controller/mhd_job.gd`
- L108: `res://scripts/view/matched_event_plot.gd`
- L121: `res://assets/research/event-comparison-20230424.json`
- L154: `res://assets/research/earth-event-20230424.json`
- L156: `res://assets/research/event-comparison-20230424.json`
- L166: `res://assets/research/mhd-20230424.json`
- L167: `res://assets/research/mms1-20230424-track.json`
- L174: `res://assets/research/earth-pressure-pulse.json`
- L185: `res://scripts/controller/research_load_job.gd`

## scripts/ui/immersive_main.gd

SHA-256: `7f2ee9f4ece9241dfcd0a9fcb6dbc1d79d9a3e20fa20004417a66662e1227972`

### 함수

- L65: `func build_ui() -> void:`
- L261: `func make_window(title_text: String, dimensions: Vector2i) -> Window:`
- L282: `func popup_body(window: Window, width: float) -> VBoxContainer:`
- L299: `func popup_bounds(viewport_size: Vector2, transport_top: float) -> Rect2i:`
- L304: `func layout_popup(window: Window) -> void:`
- L309: `func toggle_popup(window: Window) -> void:`
- L317: `func toggle_playback() -> void:`
- L323: `func refresh_settings_transport() -> void:`
- L332: `func popup_input(window: Window,event: InputEvent) -> void:`
- L346: `func simple_spin(low: float, high: float, step_value: float, value: float, suffix: String, callback: Callable) -> SpinBox:`
- L357: `func build_time_zoom_controls(parent: Node) -> void:`
- L422: `func set_playback_rate(value: float) -> void:`
- L432: `func set_rate_unit(value: String) -> void:`
- L442: `func active_zoom() -> float:`
- L445: `func set_zoom(value: float) -> void:`
- L457: `func jump_to_arrival() -> void:`
- L474: `func build_latitude_measurements(parent: Node) -> void:`
- L491: `func show_measurements() -> void:`
- L501: `func parameter_caption(parent: Node, key: String, title: String, unit: String) -> void:`
- L530: `func build_live_controls(parent: Node) -> void:`
- L589: `func change_live_moment(_value: float) -> void:`
- L593: `func live_change(patch: Dictionary) -> void:`
- L607: `func sync_live() -> void:`
- L627: `func build_pressure_control() -> void:`
- L639: `func change_pressure(value: float) -> void:`
- L646: `func sync_pressure() -> void:`
- L652: `func sync_inputs() -> void:`
- L657: `func build_display_controls(parent: Node) -> void:`
- L674: `func sync_scale() -> void:`
- L679: `func change_scale(value: float, minimum: bool) -> void:`
- L690: `func apply_settings() -> void:`
- L709: `func play() -> void:`
- L716: `func pause_playback() -> void:`
- L721: `func set_research_active(active: bool) -> void:`
- L746: `func replay() -> void:`
- L750: `func continue_from_frame() -> void:`
- L758: `func toggle_recording() -> void:`
- L765: `func sync_lock() -> void:`
- L782: `func show_overview() -> void:`
- L790: `func show_local_view(closeup: bool = false) -> void:`
- L797: `func toggle_fullscreen() -> void:`
- L801: `func _process(delta: float) -> void:`
- L860: `func _input(event: InputEvent) -> void:`
- L890: `func cancel_sweep() -> void:`
- L896: `func set_particles_enabled(enabled: bool) -> void:`
- L910: `func start_sweep() -> void:`
- L916: `func single_step() -> void:`
- L933: `func load_file(path: String) -> void:`
- L942: `func capture_ui() -> void:`
- L1029: `func settle_field_geometry() -> void:`
- L1036: `func capture_precision(path: String) -> bool:`
- L1117: `func capture_observations(folder: String) -> bool:`
- L1126: `func capture_research(folder: String) -> bool:`

### 지속 상태

- L4: `var settings_window: Window`
- L5: `var telemetry_window: Window`
- L6: `var locked_buttons: Array[Button] = []`
- L7: `var live_enabled: CheckBox`
- L8: `var live_moment: SpinBox`
- L9: `var live_distance: SpinBox`
- L10: `var live_angle: SpinBox`
- L11: `var live_radius: SpinBox`
- L12: `var live_y: SpinBox`
- L13: `var live_ni: SpinBox`
- L14: `var live_geometry: OptionButton`
- L15: `var live_placement: OptionButton`
- L16: `var pressure_input: SpinBox`
- L17: `var pressure_summary: Label`
- L18: `var map_low: SpinBox`
- L19: `var map_high: SpinBox`
- L20: `var map_units: OptionButton`
- L21: `var live_sync: bool = false`
- L22: `var last_locked: bool = false`
- L23: `var header_readout: Label`
- L24: `var physics_runner: Node`
- L25: `var sweep_runner: Node`
- L26: `var cancel_sweep_button: Button`
- L27: `var bottom_sweep_label: Label`
- L28: `var particles_check: CheckBox`
- L29: `var layer_checks: Dictionary={}`
- L30: `var live_exponent: SpinBox`
- L31: `var moment_slider: HSlider`
- L32: `var moment_readout: Label`
- L33: `var rate_slider: HSlider`
- L34: `var rate_readout: Label`
- L35: `var zoom_slider: HSlider`
- L36: `var zoom_readout: Label`
- L37: `var parameter_help: AcceptDialog`
- L38: `var info_buttons: Dictionary={}`
- L39: `var live_planet: CheckBox`
- L40: `var wind_density: HSlider`
- L41: `var wind_density_label: Label`
- L42: `var wind_context: Label`
- L43: `var rate_input: SpinBox`
- L44: `var rate_unit_factor: float=1.0`
- L45: `var start_options: OptionButton`
- L46: `var observation_tab: VBoxContainer`
- L47: `var latitude_tab: VBoxContainer`
- L48: `var latitude_plot: Control`
- L49: `var category_options: OptionButton`
- L50: `var distance_slider: HSlider`
- L51: `var research_player:=preload("res://scripts/controller/research_player.gd").new()`
- L52: `var research_view: Control`
- L53: `var research_panel: VBoxContainer`
- L54: `var coupled_panel: VBoxContainer`
- L55: `var research_active: bool=false`
- L56: `var settings_layout: VBoxContainer`
- L57: `var settings_scroll: ScrollContainer`
- L58: `var settings_play: Button`
- L59: `var settings_state: Label`
- L60: `var settings_apply: Button`
- L61: `var bottom_panel: Control`
- L62: `var result_context:=preload("res://scripts/model/result_context.gd").new()`
- L63: `var workspace: Control`

### 리소스 참조

- L1: `res://scripts/ui/main.gd`
- L3: `res://scripts/view/continuous_view.gd`
- L51: `res://scripts/controller/research_player.gd`
- L62: `res://scripts/model/result_context.gd`
- L80: `res://scripts/ui/unified_workspace.gd`
- L87: `res://scripts/controller/physics_runner.gd`
- L89: `res://scripts/controller/physics_runner.gd`
- L94: `res://scripts/view/research_view.gd`
- L215: `res://scripts/ui/research_controls.gd`
- L221: `res://scripts/ui/coupled_controls.gd`
- L481: `res://scripts/view/latitude_plot.gd`
- L945: `res://docs/validation/continuous-view.png`
- L949: `res://scripts/diagnostics/particle_line_capture.gd`
- L953: `res://scripts/diagnostics/mhd_line_capture.gd`
- L957: `res://scripts/diagnostics/event_render_capture.gd`
- L961: `res://scripts/diagnostics/unified_render_capture.gd`
- L1064: `res://scripts/physics/particle_engine.gd`
- L1118: `res://assets/research/omni-event.json`
- L1128: `res://assets/research/mhd-case.json`

## scripts/ui/language.gd

SHA-256: `dc046763ee6a5844970adda306315b3202cf85f88f22d2b2557d87dd5320dbe3`

### 함수

- L28: `static func text(value: String) -> String:`
- L35: `static func font() -> FontVariation:`

### 리소스 참조

- L37: `res://assets/fonts/NotoSansKR.ttf`

## scripts/ui/main.gd

SHA-256: `59982ee3b89cf76f41dd9278555e338766385a502eadc80784ea9bc4ad64918e`

### 함수

- L55: `func _ready() -> void:`
- L73: `func initialize_camera() -> void:`
- L77: `func make_theme() -> void:`
- L133: `func label(parent: Node, text: String, font_size: int = 13, color: String = "263f55") -> Label:`
- L142: `func note(parent: Node, text: String) -> Label:`
- L148: `func button(parent: Node, text: String, callback: Callable) -> Button:`
- L155: `func row(parent: Node) -> HBoxContainer:`
- L160: `func section(parent: Node, title: String, expanded: bool = false) -> VBoxContainer:`
- L180: `func option(parent: Node, values: Array, callback: Callable) -> OptionButton:`
- L189: `func numeric(parent: Node, key: String, title: String, unit: String, low: float, high: float, step_value: float, scale: float = 1.0, logarithmic: bool = false) -> SpinBox:`
- L225: `func parameter_caption(parent: Node, _key: String, title: String, _unit: String) -> void:`
- L228: `func scroll_panel(parent: Node, width: float) -> VBoxContainer:`
- L244: `func build_ui() -> void:`
- L378: `func show_help() -> void:`
- L381: `func show_overview() -> void:`
- L389: `func show_local_view(closeup: bool = false) -> void:`
- L400: `func build_parameters(parent: Node) -> void:`
- L518: `func build_telemetry(parent: Node) -> void:`
- L566: `func refresh_spin_text(spin: SpinBox) -> void:`
- L576: `func assign_spin(spin: SpinBox, value: float) -> void:`
- L583: `func update_equivalent_field() -> void:`
- L587: `func sync_inputs() -> void:`
- L617: `func update_wind_selection() -> void:`
- L633: `func collect_pending() -> String:`
- L645: `func apply_settings() -> void:`
- L666: `func play() -> void:`
- L672: `func single_step() -> void:`
- L685: `func toggle_recording() -> void:`
- L696: `func replay() -> void:`
- L703: `func save_recording() -> void:`
- L708: `func save_settings() -> void:`
- L717: `func open_file(kind: String) -> void:`
- L722: `func load_file(path: String) -> void:`
- L757: `func export_data() -> void:`
- L760: `func show_export(result: Dictionary) -> void:`
- L766: `func list_values(text: String, scale: float) -> Array:`
- L774: `func start_sweep() -> void:`
- L790: `func set_status(message: String, error: bool = false) -> void:`
- L794: `func fmt(value: float, unit: String, factor: float = 1.0) -> String:`
- L797: `func update_telemetry() -> void:`
- L837: `func _process(delta: float) -> void:`
- L850: `func _input(event: InputEvent) -> void:`
- L873: `func capture_ui() -> void:`

### 지속 상태

- L14: `var sim := Simulation.new()`
- L15: `var sweep := Sweep.new()`
- L16: `var pending: Dictionary = {}`
- L17: `var inputs: Dictionary = {}`
- L18: `var telemetry_labels: Dictionary = {}`
- L19: `var view: Control`
- L20: `var solar_view: Control`
- L21: `var follow_arrival: bool = true`
- L22: `var rotation_buttons: Array[Button] = []`
- L23: `var plot: Control`
- L24: `var heatmap: Control`
- L25: `var status: Label`
- L26: `var clock_label: Label`
- L27: `var mode_label: Label`
- L28: `var sweep_label: Label`
- L29: `var record_button: Button`
- L30: `var timeline: HSlider`
- L31: `var dialog: FileDialog`
- L32: `var custom_editor: TextEdit`
- L33: `var comparison_label: Label`
- L34: `var environment_label: Label`
- L35: `var distances_input: LineEdit`
- L36: `var moments_input: LineEdit`
- L37: `var sweep_duration: SpinBox`
- L38: `var ui_sync: bool = false`
- L39: `var ui_elapsed: float = 0.0`
- L40: `var last_shown_error := ""`
- L41: `var load_kind := "config"`
- L42: `var custom_dirty: bool = false`
- L43: `var planet_options: OptionButton`
- L44: `var placement_options: OptionButton`
- L45: `var geometry_options: OptionButton`
- L46: `var species_options: OptionButton`
- L47: `var wind_options: OptionButton`
- L48: `var shield_check: CheckBox`
- L49: `var parameter_tabs: TabContainer`
- L50: `var parameter_root: Node`
- L51: `var left_panel: Control`
- L52: `var right_panel: Control`
- L53: `var help_dialog: AcceptDialog`

### 리소스 참조

- L2: `res://scripts/model/config.gd`
- L3: `res://scripts/controller/simulation.gd`
- L4: `res://scripts/controller/data_io.gd`
- L5: `res://scripts/controller/sweep.gd`
- L6: `res://scripts/view/simulation_view.gd`
- L7: `res://scripts/view/solar_system_view.gd`
- L8: `res://scripts/physics/solar_source.gd`
- L9: `res://scripts/view/plot.gd`
- L10: `res://scripts/view/heatmap.gd`
- L11: `res://scripts/physics/em.gd`
- L12: `res://scripts/model/number_format.gd`
- L13: `res://scripts/ui/language.gd`
- L67: `res://scripts/controller/mhd_package_check.gd`
- L564: `res://docs/PHYSICS.md`
- L900: `res://docs/validation/redesign-ui-results.json`
- L912: `res://docs/validation`
- L913: `res://docs/validation/interface.png`

## scripts/ui/research_controls.gd

SHA-256: `b00457c1824a4afd12a5ba500363f869c862d237fc985e4d70d6e42248b0653d`

### 함수

- L19: `func _ready() -> void:`
- L99: `func choose_file(kind: String) -> void:`
- L103: `func show_magnetic_comparison_range() -> void:`
- L113: `func open_data(path: String) -> void:`
- L118: `func show_current_data() -> void:`
- L141: `func refresh() -> void:`
- L155: `func export_probe() -> void:`

### 지속 상태

- L2: `var shell: Control`
- L3: `var player: RefCounted`
- L4: `var viewer: Control`
- L5: `var source_label: Label`
- L6: `var readout: Label`
- L7: `var timeline: HSlider`
- L8: `var import_dialog: FileDialog`
- L9: `var open_kind: String="dataset"`
- L10: `var sync: bool=false`
- L11: `var last_probe: String=""`
- L12: `var probe_spins: Array=[]`
- L13: `var probe_plot: Control`
- L14: `var quantity_options: OptionButton`
- L15: `var automatic_range_check: CheckBox`
- L16: `var range_low: SpinBox`
- L17: `var range_high: SpinBox`

### 리소스 참조

- L24: `res://assets/research/omni-event.json`
- L25: `res://assets/research/mhd-case.json`
- L80: `res://scripts/view/research_probe_plot.gd`

## scripts/ui/unified_workspace.gd

SHA-256: `5b2524f80d65df4fecb54ac1724d3785369555e7642020682030bfaa3e6593cb`

### 함수

- L27: `func _ready() -> void:`
- L58: `func add_view(viewer: Control) -> void:`
- L63: `func choose_source(value: String) -> void:`
- L74: `func select_quantity(value: String) -> void:`
- L78: `func change_palette() -> void:`
- L85: `func sync_palette() -> void:`
- L102: `func source_changed() -> void:`
- L106: `func select_probe(position: PackedFloat64Array) -> void:`
- L112: `func fit_result() -> void:`
- L117: `func _process(_delta: float) -> void:`
- L162: `func refresh_readout() -> void:`

### 지속 상태

- L5: `var shell: Control`
- L6: `var context: RefCounted`
- L7: `var canvas: Control`
- L8: `var plot: Control`
- L9: `var source_options: OptionButton`
- L10: `var quantity_options: OptionButton`
- L11: `var checks: Dictionary={}`
- L12: `var low: SpinBox`
- L13: `var high: SpinBox`
- L14: `var unit_options: OptionButton`
- L15: `var scale_options: OptionButton`
- L16: `var plane_options: OptionButton`
- L17: `var offset: SpinBox`
- L18: `var readout: Label`
- L19: `var model_label: Label`
- L20: `var line_density: SpinBox`
- L21: `var syncing: bool=false`
- L22: `var last_source: String=""`
- L23: `var last_style: String=""`
- L24: `var camera_ready: bool=false`
- L25: `var body_renderer: Node`

### 리소스 참조

- L3: `res://scripts/model/result_palette.gd`
- L4: `res://scripts/model/number_format.gd`
- L54: `res://scripts/view/result_plot.gd`
- L55: `res://scripts/view/planet_renderer.gd`
- L68: `res://assets/research/omni-event.json`
- L69: `res://assets/research/mhd-case.json`

## scripts/view/continuous_view.gd

SHA-256: `49558564ed5f242e992921baea74670c440e690e538213f26fce34ca4d3e05d7`

### 함수

- L48: `func trajectory_visible(id: int) -> bool:`
- L52: `func display_time() -> float:`
- L55: `func advance_preview(delta: float) -> void:`
- L59: `func _ready() -> void:`
- L89: `func invalidate() -> void:`
- L93: `func reset_view() -> void:`
- L98: `func fit_overview() -> void:`
- L106: `func overview_zoom() -> float:`
- L111: `func focus_planet() -> void:`
- L121: `func focus_satellite() -> void:`
- L131: `func screen(p: Vector2) -> Vector2:`
- L135: `func world(p: Vector2) -> Vector2:`
- L139: `func unit_factor() -> float:`
- L142: `func field_color(b: float, alpha: float = 1.0) -> Color:`
- L148: `func _gui_input(event: InputEvent) -> void:`
- L171: `func _process(delta: float) -> void:`
- L193: `func update_trails() -> void:`
- L225: `func solar_position() -> Vector2:`
- L228: `func solar_radius() -> float:`
- L231: `func update_stream() -> void:`
- L234: `func text_at(p: Vector2, value: String, color := Color("b1c8dc"), pixels: int = 12) -> void:`
- L237: `func elapsed_text(seconds: float) -> String:`
- L240: `func draw_trajectories(engine: RefCounted) -> void:`
- L267: `func draw_boundary(r_m: float, color: Color, caption: String) -> void:`
- L282: `func _draw() -> void:`
- L346: `func draw_solar_inset(t: float) -> void:`
- L361: `func draw_coordinates() -> void:`
- L388: `func draw_educational_layers(t: float) -> void:`
- L400: `func draw_legend() -> void:`

### 지속 상태

- L8: `var sim: RefCounted`
- L9: `var layers := {"Wind streams":true,"Field lines":true,"Field map":true,"Particles":false,"Impacts":true,"Boundaries":true,"Indicators":true,"Coordinate grid":true,"Coordinate readout":true,"OFF overlay":false,"Solar flare (illustrative)":false,"Infrared":false,"Visible":false,"Ultraviolet":false,"X-rays":false,"Gamma rays":false}`
- L10: `var field_layer := "Combined"`
- L11: `var field_min_t: float = 1e-9`
- L12: `var field_max_t: float = 1e-4`
- L13: `var field_unit := "nT"`
- L14: `var field_logarithmic: bool = true`
- L15: `var line_density: int = 42`
- L16: `var pressure_shape: bool = false`
- L17: `var center := Vector2.ZERO`
- L18: `var zoom: float = 30.0`
- L19: `var rotation_view: float = 0.0`
- L20: `var overview: bool = true`
- L21: `var mouse_world := Vector2.ZERO`
- L22: `var dragging: bool = false`
- L23: `var cache_dirty: bool = true`
- L24: `var trails: Dictionary = {}`
- L25: `var trail_time: float = -1.0`
- L26: `var trail_branch: bool = true`
- L27: `var planet_renderer: Node`
- L28: `var sun_renderer: Node`
- L29: `var overlay: Node2D`
- L30: `var stream: ColorRect`
- L31: `var stream_material: ShaderMaterial`
- L32: `var font: Font`
- L33: `var stars: Array = []`
- L34: `var last_revision: int = -1`
- L35: `var last_draw_time: float = -1.0`
- L36: `var last_settings := ""`
- L37: `var frame_ms: float = 0.0`
- L38: `var visual_phase: float = 0.0`
- L39: `var preview_time_s: float = 0.0`
- L40: `var playback_rate: float = 100.0`
- L41: `var wind_paths: MeshInstance2D`
- L42: `var visible_trajectory_count: int=0`
- L43: `var auto_planet_camera: bool=true`
- L44: `var unified: bool=false`
- L45: `var show_trajectories: bool=true`
- L46: `var trajectory_overlay: Node2D`

### 리소스 참조

- L4: `res://scripts/physics/em.gd`
- L5: `res://scripts/physics/solar_source.gd`
- L6: `res://scripts/model/number_format.gd`
- L7: `res://scripts/ui/language.gd`
- L69: `res://scripts/view/field_overlay.gd`
- L71: `res://scripts/view/trajectory_overlay.gd`
- L72: `res://scripts/view/wind_paths.gd`
- L74: `res://scripts/view/planet_renderer.gd`
- L75: `res://scripts/view/sun_renderer.gd`

## scripts/view/field_geometry.gd

SHA-256: `5cc7fdcee0794b454e6a39f105114ecf7271a87848d6a8cddad69a53da5e24ec`

### 함수

- L8: `static func state_key(c: Dictionary,epoch: float,layer: String,domain: Dictionary,revision: int) -> String:`
- L19: `static func cache_key(c: Dictionary,epoch: float,layer: String,count: int,domain: Dictionary,revision: int) -> String:`
- L22: `func generate(c: Dictionary, epoch: float, layer: String, count: int, domain: Dictionary) -> void:`

### 지속 상태

- L6: `var result: Dictionary = {}`

### 리소스 참조

- L3: `res://scripts/physics/fields.gd`
- L4: `res://scripts/physics/em.gd`
- L5: `res://scripts/physics/solar_source.gd`

## scripts/view/field_overlay.gd

SHA-256: `c700d64bb530ed21d4ec0d7e609919c93acd11f85501d77ba1b3b4352ced5b42`

### 함수

- L23: `func _ready() -> void:`
- L38: `func _exit_tree() -> void:`
- L42: `func clear() -> void:`
- L49: `func install(result: Dictionary,key: String,state: String) -> void:`
- L57: `func accept_integrated_result(view: Control,payload: Dictionary) -> void:`
- L62: `func update(view: Control) -> void:`
- L124: `func configure_map(c: Dictionary, domain: Dictionary, layer: String) -> void:`

### 지속 상태

- L5: `var map: ColorRect`
- L6: `var lines: MeshInstance2D`
- L7: `var map_material: ShaderMaterial`
- L8: `var line_material: ShaderMaterial`
- L9: `var task: int = -1`
- L10: `var job: RefCounted`
- L11: `var requested_key := ""`
- L12: `var completed_key := ""`
- L13: `var generation_ms: float = 0.0`
- L14: `var generation_count: int = 0`
- L15: `var generation_time: float = -1.0`
- L16: `var pending: bool = false`
- L17: `var uniform_revision: int = -1`
- L18: `var uniform_layer := ""`
- L19: `var uniform_branch: bool = true`
- L20: `var generation_state_key: String=""`
- L21: `var coherent_updates: bool=false`

### 리소스 참조

- L2: `res://scripts/physics/em.gd`
- L3: `res://scripts/physics/solar_source.gd`
- L4: `res://scripts/view/field_geometry.gd`
- L28: `res://assets/shaders/field_map.gdshader`
- L34: `res://assets/shaders/field_lines.gdshader`

## scripts/view/heatmap.gd

SHA-256: `64f6e93381d7a6c0716e46f1cab8739e659e591359e29adeeb39aacc8fd13083`

### 함수

- L6: `func _ready() -> void:`
- L10: `func _draw() -> void:`

### 지속 상태

- L3: `var sweep: RefCounted`
- L4: `var font := ThemeDB.fallback_font`

### 리소스 참조

- L2: `res://scripts/model/number_format.gd`

## scripts/view/latitude_plot.gd

SHA-256: `255da491f62aa67e3b90e7236aead8db122751c062980ba6cd9c7c539a6a271c`

### 함수

- L8: `func _ready() -> void:`
- L12: `func _draw() -> void:`

### 지속 상태

- L4: `var sim: RefCounted`
- L5: `var metric: String="particle_flux_m2_s"`
- L6: `var font: Font`

### 리소스 참조

- L2: `res://scripts/model/number_format.gd`
- L3: `res://scripts/ui/language.gd`

## scripts/view/matched_event_plot.gd

SHA-256: `b06811e369bf863efd5efce476cfbc9086f0e853390d0dab25f26aaefc8aee79`

### 함수

- L10: `func _ready() -> void:`
- L14: `func _draw() -> void:`

### 지속 상태

- L5: `var event: RefCounted`
- L6: `var metric: String="b"`
- L7: `var font: Font`

### 리소스 참조

- L2: `res://scripts/ui/language.gd`
- L3: `res://scripts/model/number_format.gd`
- L4: `res://scripts/model/matched_event.gd`

## scripts/view/planet_renderer.gd

SHA-256: `9472caa24bcc845cfa0000137b75c978ead26afc3155fd5e4b3018ba2d6aeac6`

### 함수

- L13: `func _ready() -> void:`
- L53: `func make_rings() -> ImmediateMesh:`
- L65: `func set_planet(name: String) -> void:`

### 지속 상태

- L6: `var viewport: SubViewport`
- L7: `var globe: MeshInstance3D`
- L8: `var atmosphere: MeshInstance3D`
- L9: `var rings: MeshInstance3D`
- L10: `var planet_name := ""`
- L11: `var texture: ViewportTexture`

### 리소스 참조

- L3: `res://assets/shaders/planet.gdshader`
- L4: `res://assets/shaders/atmosphere.gdshader`
- L71: `res://assets/planets/`
- L77: `res://assets/planets/2k_earth_nightmap.jpg`
- L78: `res://assets/planets/2k_earth_clouds.jpg`

## scripts/view/plot.gd

SHA-256: `5f9ceea0e9cd59967c0ecdb0e6f6017a34f4581d75eed5e06078d6cdcf641fa5`

### 함수

- L7: `func _ready() -> void:`
- L10: `func _draw() -> void:`
- L44: `func panel_style() -> StyleBoxFlat:`

### 지속 상태

- L3: `var sim: RefCounted`
- L4: `var metric: String = "Flux"`
- L5: `var font := ThemeDB.fallback_font`

### 리소스 참조

- L2: `res://scripts/model/number_format.gd`

## scripts/view/research_geometry_job.gd

SHA-256: `b07a01e6bbe78499a7f52217d70da08c021ebc7fb559b8f91cf2fa50ced26a88`

### 함수

- L27: `func run(d: RefCounted,time: float,options: Dictionary) -> void:`
- L93: `func metric_keys() -> Array:`

### 지속 상태

- L5: `var field: String="n_m3"`
- L6: `var plane: int=2`
- L7: `var offset_r: float=0.0`
- L8: `var density: int=24`
- L9: `var show_magnetic: bool=true`
- L10: `var show_velocity: bool=true`
- L11: `var show_map: bool=true`
- L12: `var show_paths: bool=false`
- L13: `var logarithmic: bool=false`
- L14: `var automatic_range: bool=true`
- L15: `var low: float=0.1`
- L16: `var high: float=30.0`
- L17: `var field_low: float=0.0`
- L18: `var field_high: float=1.0`
- L19: `var slice_bounds:=Rect2()`
- L20: `var velocity_lines: Array=[]`
- L21: `var magnetic_lines: Array=[]`
- L22: `var path_lines: Array=[]`
- L23: `var line_values: Dictionary={}`
- L24: `var sampling_ms: float=0.0`
- L25: `var result: Dictionary={}`

### 리소스 참조

- L2: `res://scripts/model/result_palette.gd`
- L3: `res://scripts/model/research_dataset.gd`

## scripts/view/research_probe_plot.gd

SHA-256: `9a4330017bf7ebfed3f6226cc5e48237d09f758a3e621299fed7cfbac47e3ac9`

### 함수

- L11: `func _ready() -> void:`
- L15: `func refresh() -> void:`
- L27: `func _draw() -> void:`

### 지속 상태

- L5: `var player: RefCounted`
- L6: `var viewer: Control`
- L7: `var signature: String=""`
- L8: `var samples: Array=[]`
- L9: `var font: Font`

### 리소스 참조

- L2: `res://scripts/model/research_dataset.gd`
- L3: `res://scripts/ui/language.gd`
- L4: `res://scripts/model/number_format.gd`

## scripts/view/research_view.gd

SHA-256: `7038272ad1424e2f5ada7980f47b1093b16e66a5cf83cd7c01fc97d909af41e9`

### 함수

- L48: `func _ready() -> void:`
- L54: `func fit() -> void:`
- L66: `func plane_indices() -> Array:`
- L69: `func screen(p: Vector2) -> Vector2:`
- L72: `func world(p: Vector2) -> Vector2:`
- L76: `func project(p: Vector3) -> Vector2:`
- L80: `func _gui_input(event: InputEvent) -> void:`
- L98: `func _process(_delta: float) -> void:`
- L141: `func style_key() -> String:`
- L145: `func metric(s: Dictionary) -> float:`
- L148: `func _exit_tree() -> void:`
- L151: `func metric_label() -> String:`
- L155: `func display_factor() -> float:`
- L158: `func rebuild(index: int) -> void:`
- L165: `func text_at(p: Vector2,t: String,color: Color=Color("c4d8e8"),font_size: int=13) -> void:`
- L168: `func _draw() -> void:`
- L220: `func draw_observations() -> void:`

### 지속 상태

- L8: `var player: RefCounted`
- L9: `var font: Font`
- L10: `var field: String="n_m3"`
- L11: `var plane: int=2`
- L12: `var offset_r: float=0.0`
- L13: `var density: int=24`
- L14: `var show_magnetic: bool=true`
- L15: `var automatic_range: bool=true`
- L16: `var low: float=0.1`
- L17: `var high: float=30.0`
- L18: `var center:=Vector2(8,0)`
- L19: `var zoom: float=15.0`
- L20: `var dragging: bool=false`
- L21: `var texture: ImageTexture`
- L22: `var slice_bounds:=Rect2()`
- L23: `var velocity_lines: Array=[]`
- L24: `var magnetic_lines: Array=[]`
- L25: `var cache_key: String=""`
- L26: `var draw_time: float=-INF`
- L27: `var field_low: float=0.0`
- L28: `var field_high: float=1.0`
- L29: `var sampling_ms: float=0.0`
- L30: `var geometry_job: RefCounted`
- L31: `var geometry_task: int=-1`
- L32: `var geometry_token: String=""`
- L33: `var geometry_needed: bool=false`
- L34: `var geometry_message: String=""`
- L35: `var cache_style: String=""`
- L36: `var geometry_field_time: float=0.0`
- L37: `var unified: bool=false`
- L38: `var result_context: RefCounted`
- L39: `var logarithmic: bool=false`
- L40: `var show_velocity: bool=true`
- L41: `var show_map: bool=true`
- L42: `var show_paths: bool=false`
- L43: `var show_observations: bool=true`
- L44: `var path_lines: Array=[]`
- L45: `var line_values: Dictionary={}`
- L46: `var planet_texture: Texture2D`

### 리소스 참조

- L4: `res://scripts/model/result_palette.gd`
- L6: `res://scripts/model/number_format.gd`
- L7: `res://scripts/ui/language.gd`
- L146: `res://scripts/model/research_dataset.gd`
- L160: `res://scripts/view/research_geometry_job.gd`

## scripts/view/result_plot.gd

SHA-256: `75900848a01070c5070466c374818efb583a1d894e9043467597ff4fcb268018`

### 함수

- L12: `func update_y_range() -> void:`
- L21: `func _ready() -> void:`
- L24: `func _process(_delta: float) -> void:`
- L32: `func _draw() -> void:`

### 지속 상태

- L5: `var context: RefCounted`
- L6: `var font: Font`
- L7: `var rows: Array=[]`
- L8: `var signature: String=""`
- L9: `var y_low: float=0.0`
- L10: `var y_high: float=1.0`

### 리소스 참조

- L3: `res://scripts/ui/language.gd`
- L4: `res://scripts/model/number_format.gd`

## scripts/view/simulation_view.gd

SHA-256: `c0cd34b7a5c18016547745c14fee1a2f4212f961742af0b52c0d97e041025bf4`

### 함수

- L28: `func _ready() -> void:`
- L41: `func invalidate() -> void:`
- L45: `func reset_view() -> void:`
- L51: `func focus_planet() -> void:`
- L56: `func focus_satellite() -> void:`
- L62: `func screen(world: Vector2) -> Vector2:`
- L66: `func world(pos: Vector2) -> Vector2:`
- L70: `func _gui_input(event: InputEvent) -> void:`
- L88: `func _process(delta: float) -> void:`
- L116: `func text_at(pos: Vector2, text: String, color := Color("aebfd2"), font_size: int = 12) -> void:`
- L119: `func field_color(b_t: float, alpha: float = 1.0) -> Color:`
- L127: `func build_field_cache() -> void:`
- L174: `func grid() -> void:`
- L191: `func draw_particles(engine: RefCounted, ghost: bool) -> void:`
- L207: `func draw_boundary(r_m: float, color: Color, caption: String) -> void:`
- L222: `func _draw() -> void:`

### 지속 상태

- L7: `var sim: RefCounted`
- L8: `var layers := {"Field lines": true, "Field map": false, "Particles": true, "Impacts": true, "Boundaries": true, "Indicators": true, "OFF overlay": false, "Solar flare (illustrative)": false, "Infrared": false, "Visible": false, "Ultraviolet": false, "X-rays": false, "Gamma rays": false}`
- L9: `var field_layer := "Combined"`
- L10: `var center := Vector2(-4.0, 0.0)`
- L11: `var zoom: float = 22.0`
- L12: `var rotation_view: float = 0.0`
- L13: `var mouse_world := Vector2.ZERO`
- L14: `var dragging := false`
- L15: `var field_paths: Array = []`
- L16: `var field_cells: Array = []`
- L17: `var cache_age: float = 100.0`
- L18: `var cached_time: float = -100.0`
- L19: `var cache_key := ""`
- L20: `var cache_dirty: bool = true`
- L21: `var font: Font`
- L22: `var trails: Dictionary = {}`
- L23: `var planet_renderer: Node`
- L24: `var stars: Array = []`
- L25: `var trail_time: float = -1.0`
- L26: `var trail_branch: bool = true`

### 리소스 참조

- L2: `res://scripts/physics/em.gd`
- L3: `res://scripts/physics/solar_source.gd`
- L4: `res://scripts/model/number_format.gd`
- L5: `res://scripts/view/planet_renderer.gd`
- L6: `res://scripts/ui/language.gd`

## scripts/view/solar_system_view.gd

SHA-256: `a727908ef077a083d6fa0f67edbabfe18fef8d5c6f72acf1641f4a2b681bde80`

### 함수

- L21: `func _ready() -> void:`
- L34: `func set_compact(value: bool) -> void:`
- L42: `func reset_view() -> void:`
- L47: `func focus_sun() -> void:`
- L54: `func base_sun() -> Vector2:`
- L57: `func solar_position() -> Vector2:`
- L60: `func planet_position() -> Vector2:`
- L63: `func _gui_input(event: InputEvent) -> void:`
- L79: `func _process(_delta: float) -> void:`
- L86: `func text_at(p: Vector2, text: String, color := Color("a4bacc"), pixels: int = 12) -> void:`
- L89: `func elapsed_text(seconds: float) -> String:`
- L98: `func draw_stream(source: Vector2, target: Vector2, radius: float, speed: float, launch_s: float, color: Color, duration: float = INF) -> void:`
- L133: `func _draw() -> void:`

### 지속 상태

- L9: `var sim: RefCounted`
- L10: `var sun: Node`
- L11: `var planet: Node`
- L12: `var font: Font`
- L13: `var compact: bool = false`
- L14: `var visual_zoom: float = 1.0`
- L15: `var pan := Vector2.ZERO`
- L16: `var dragging: bool = false`
- L17: `var stars: Array = []`
- L18: `var show_streams: bool = true`

### 리소스 참조

- L3: `res://scripts/physics/em.gd`
- L4: `res://scripts/physics/solar_source.gd`
- L5: `res://scripts/model/number_format.gd`
- L6: `res://scripts/ui/language.gd`
- L7: `res://scripts/view/sun_renderer.gd`
- L8: `res://scripts/view/planet_renderer.gd`

## scripts/view/sun_renderer.gd

SHA-256: `4fb4a79d1465b56a9b6f8edb5b691a1a7d64babdec83949a3bf71b9a7126a379`

### 함수

- L8: `func _ready() -> void:`
- L23: `func set_time(time_s: float) -> void:`

### 지속 상태

- L3: `var viewport: SubViewport`
- L4: `var texture: ViewportTexture`
- L5: `var material: ShaderMaterial`
- L6: `var last_time: float = -1.0`

### 리소스 참조

- L2: `res://assets/shaders/sun.gdshader`

## scripts/view/trajectory_overlay.gd

SHA-256: `fe7f52fbca1e4fc3270654e8f8015b879d43963d82f9b8faef882fd46d9ccef2`

### 함수

- L5: `func _ready() -> void:`
- L13: `func _draw() -> void:`

### 지속 상태

- L3: `var segments:=PackedVector2Array()`

### 리소스 참조

- L8: `res://assets/shaders/field_map.gdshader`

## scripts/view/wind_paths.gd

SHA-256: `067a5584b4a9a78c7fd9bdc7e8cd62586b5a5b0683c8db7a9c24a124d8ad4d5a`

### 함수

- L9: `func _ready() -> void:`
- L12: `func update_paths(_view: Control,_delta: float) -> void:`

### 지속 상태

- L4: `var base_count: int=32`
- L5: `var line_count: int=0`
- L6: `var mesh_builds: int=0`
- L7: `var preview: bool=false`

