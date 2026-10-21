extends Node
const Job = preload("res://scripts/controller/physics_job.gd")
var task: int=-1
var job: RefCounted
var token: Dictionary={}
var debt: float=0.0
var last_job_ms: float=0.0
var publish_ms: float=0.0
var published_batches: int=0
var generation: int=0
const MAX_UPDATES_PER_SECOND: float=15.0
var launch_elapsed: float=0.0
var launched_batches: int=0
var published_geometry: Dictionary={}

func invalidate() -> void:
	generation+=1
	debt=0.0
	launch_elapsed=0.0
	published_geometry={}

func _exit_tree() -> void:
	if task>=0: WorkerThreadPool.wait_for_task_completion(task)

func eligible(sim: RefCounted) -> bool:
	return sim.running and not sim.busy and sim.replay_index<0 and not sim.in_transit()

func tick(sim: RefCounted, delta: float, enabled: bool = true, magnetic_geometry: Dictionary = {}) -> void:
	if task>=0 and WorkerThreadPool.is_task_completed(task):
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
		if enabled and token.generation==generation and eligible(sim) and token.instance==sim.get_instance_id() and token.revision==sim.field_revision and token.step==sim.step_index and token.frames==sim.frames.size() and token.recording==sim.recording and token.record_generation==sim.record_generation:
			var started := Time.get_ticks_usec()
			var result: Dictionary=job.result
			sim.restore(result.state,false)
			sim.accumulator=result.accumulator
			sim.history.append_array(result.history)
			sim.last_history_time=result.last_history_time
			sim.frames.append_array(result.frames)
			sim.record_phase=result.record_phase
			sim.recording_bytes=result.recording_bytes
			sim.recording=result.recording
			sim.running=result.running
			sim.last_error=result.last_error
			last_job_ms=result.elapsed_ms
			publish_ms=float(Time.get_ticks_usec()-started)/1000.0
			published_batches+=1
			published_geometry=result.get("magnetic_geometry",{})
		job=null
	if not enabled:
		debt=0.0
		launch_elapsed=0.0
		return
	if not eligible(sim):
		debt=0.0
		if sim.running and not sim.busy: sim.tick(delta)
		return
	debt=minf(debt+delta,0.5)
	launch_elapsed+=maxf(delta,0.0)
	if task>=0: return
	if launch_elapsed+1e-9<1.0/MAX_UPDATES_PER_SECOND:return
	launch_elapsed=0.0
	job=Job.new()
	token={"generation":generation,"instance":sim.get_instance_id(),"revision":sim.field_revision,"step":sim.step_index,"frames":sim.frames.size(),"recording":sim.recording,"record_generation":sim.record_generation}
	var controls := {"last_history_time":sim.last_history_time,"speed":sim.speed,"accumulator":sim.accumulator,"recording":sim.recording,"record_phase":sim.record_phase,"recording_bytes":sim.recording_bytes,"frame_count":sim.frames.size(),"stop_time_s":sim.stop_time_s}
	controls.magnetic_geometry=magnetic_geometry.duplicate(true)
	task=WorkerThreadPool.add_task(job.advance.bind(sim.config.duplicate(true),sim.snapshot(),controls,debt),false,"Paired Float64 particle integration")
	launched_batches+=1
	debt=0.0
