extends RefCounted
## Isolated numerical state; the worker never reads or writes the live scene.
const Simulation = preload("res://scripts/controller/simulation.gd")
const Geometry = preload("res://scripts/view/field_geometry.gd")
var result: Dictionary = {}

func advance(config: Dictionary, state: Dictionary, controls: Dictionary, elapsed: float) -> void:
	var started := Time.get_ticks_usec()
	var worker := Simulation.new(config)
	worker.restore(state)
	worker.history.clear()
	worker.last_history_time=controls.last_history_time
	worker.running=true
	worker.speed=controls.speed
	worker.accumulator=controls.accumulator
	worker.recording=controls.recording
	worker.record_phase=controls.record_phase
	worker.recording_bytes=controls.recording_bytes
	worker.record_frame_offset=controls.frame_count
	worker.stop_time_s=controls.get("stop_time_s",INF)
	worker.tick(elapsed)
	if worker.engine.time_s>=worker.stop_time_s: worker.running=false
	result={"state":worker.snapshot(),"accumulator":worker.accumulator,"history":worker.history,"last_history_time":worker.last_history_time,"frames":worker.frames,"record_phase":worker.record_phase,"recording_bytes":worker.recording_bytes,"recording":worker.recording,"running":worker.running,"last_error":worker.last_error,"elapsed_ms":float(Time.get_ticks_usec()-started)/1000.0}
	# Publish the numerical state together with its exact-epoch B geometry.
	# Tracing in the worker prevents a continuously advancing UI from discarding
	# every completed field job. Unchanged static geometry is reused.
	var display: Dictionary=controls.get("magnetic_geometry",{})
	if display.get("enabled",false):
		var epoch: float=worker.engine.time_s
		var domain: Dictionary=worker.engine.fields.domain()
		var key: String=Geometry.cache_key(worker.config,epoch,display.layer,display.count,domain,display.revision)
		if key!=display.cached_key:
			var geometry:=Geometry.new();geometry.generate(worker.config,epoch,display.layer,display.count,domain)
			result.magnetic_geometry={"result":geometry.result,"key":key,"state_key":Geometry.state_key(worker.config,epoch,display.layer,domain,display.revision),"revision":display.revision,"layer":display.layer,"count":display.count}
	result.elapsed_ms=float(Time.get_ticks_usec()-started)/1000.0
