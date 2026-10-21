extends RefCounted
## One selected result; shared physical sampling, published clock and display state.
const Palette=preload("res://scripts/model/result_palette.gd")
const Dataset=preload("res://scripts/model/research_dataset.gd")
const EM=preload("res://scripts/physics/em.gd")
var palette:=Palette.new()
var shell: Control
var quantity: String="b"
var layers: Dictionary={"trajectories":true,"streamlines":true,"magnetic":true,"map":true,"graph":true}
var density: int=32
var probe_m:=PackedFloat64Array([-6.0*6.371e6,0.0,0.0])
var plane: int=2
var offset_r: float=0.0
var center_m:=Vector2.ZERO
var pixels_per_m: float=30.0/6.371e6
var source_revision: String=""
var particle_samples: Array=[]
var particle_signature: String=""

func is_research() -> bool:return shell.research_active and shell.research_player.dataset!=null
func is_mhd() -> bool:return is_research() and shell.research_player.dataset.kind=="mhd"
func is_observation() -> bool:return is_research() and shell.research_player.dataset.kind=="observations"
func radius_m() -> float:return float(shell.research_player.dataset.metadata.radius_m) if is_mhd() else float(shell.sim.config.radius_m)
func requested_time() -> float:return shell.research_player.time if is_research() else shell.sim.on.time_s
func graph_time() -> float:return requested_time() if is_mhd() and shell.research_player.dataset.metadata.time_basis=="steady_state" else display_time()
func time_label() -> String:
	if is_research() and shell.research_player.dataset.metadata.time_basis in ["UTC","bow_shock_nose_UTC"]:return Time.get_datetime_string_from_unix_time(int(display_time()))+" UTC"
	if is_mhd() and shell.research_player.dataset.metadata.time_basis=="steady_state":return "정상상태 장 0 s · 관측기 %.3f s" % requested_time()
	return "표시 t=%.3f s" % display_time()
func display_time() -> float:
	if is_mhd():return shell.research_view.geometry_field_time if shell.research_view.texture!=null else shell.research_player.field_time(shell.research_player.time)
	return requested_time()

func source_key() -> String:
	if is_research():return str(shell.research_player.dataset.get_instance_id())+":"+str(shell.research_player.revision)
	return "particles:"+str(shell.sim.field_revision)+":"+str(shell.sim.config.shield_on)+":"+shell.view.field_layer

func title() -> String:
	if not is_research():return "시험 입자 · 지정 외부장 · 2D3V · "+("위성장 ON" if shell.sim.config.shield_on else "위성장 OFF")
	var metadata: Dictionary=shell.research_player.dataset.metadata
	if is_observation():return "실제 관측 입력 · "+str(metadata.title)
	return ("직접 계산 · BATS-R-US · " if metadata.has("source_job") else "공개 MHD 결과 · ")+str(metadata.title)

func unavailable(layer: String) -> String:
	if is_observation():return "관측 입력에는 공간장·개별 궤적이 없습니다." if layer!="graph" else ""
	if layer=="streamlines" and not is_mhd():return "지정장 시험 입자는 자체일관 유체 속도장을 제공하지 않습니다. 실제 입자 궤적을 보세요."
	if layer=="trajectories" and is_mhd() and shell.research_player.dataset.metadata.time_basis=="steady_state":return "정상상태 한 프레임에는 시간별 유체 경로가 없습니다. 유선을 보세요."
	return ""

func available_quantities() -> Array:
	if not is_mhd():return ["b"]
	var result: Array=["b","n_m3","speed","p_pa"]
	if not shell.research_player.dataset.metadata.get("derived_fields",[]).has("jx"):result.append("j")
	return result

func selected_probe() -> PackedFloat64Array:
	return shell.research_player.position_at(graph_time()) if is_mhd() else probe_m

func sample_at(p: PackedFloat64Array, t: float) -> Dictionary:
	if p.size()!=3:return {}
	if is_mhd():return shell.research_player.dataset.sample(p,t)
	if is_observation():return {}
	var engine: RefCounted=shell.sim.on if shell.sim.config.shield_on else shell.sim.off
	if absf(p[2])>1e-8:return {}
	var b: PackedFloat64Array=engine.fields.magnetic(p,t,shell.sim.config.shield_on,shell.view.field_layer)
	return {"bx":b[0],"by":b[1],"bz":b[2]}

func metric_si(sample: Dictionary) -> Variant:
	if sample.is_empty():return null
	return Dataset.metric_si(sample,quantity)

func sample_display() -> Dictionary:
	var p: PackedFloat64Array=selected_probe()
	var fields: Dictionary=sample_at(p,display_time())
	return {"position_m":p,"time_s":display_time(),"fields":fields,"value_si":metric_si(fields),"source":source_key()}

func graph_rows() -> Array:
	var rows: Array=[]
	if is_mhd():
		var player: RefCounted=shell.research_player
		if player.dataset.metadata.time_basis=="steady_state" and not player.track.is_empty():
			for row in player.probe_rows():rows.append({"time_s":row.observer_time_s,"value_si":metric_si(row.fields)})
		else:
			for t in player.dataset.times:
				var p: PackedFloat64Array=player.position_at(t)
				rows.append({"time_s":t,"value_si":metric_si(sample_at(p,t))})
	elif not is_observation():
		var key: String=source_key()+":"+str(probe_m)+":"+quantity
		var t: float=display_time()
		if key!=particle_signature or (not particle_samples.is_empty() and t<particle_samples[-1].time_s):particle_samples=[];particle_signature=key
		if particle_samples.is_empty() or t!=particle_samples[-1].time_s:
			particle_samples.append({"time_s":t,"value_si":metric_si(sample_at(probe_m,t))})
			if particle_samples.size()>600:particle_samples.pop_front()
		rows=particle_samples.duplicate()
	return rows

func capture_camera() -> void:
	var viewer: Control=shell.research_view if is_research() else shell.view
	var r: float=radius_m()
	center_m=viewer.center*r;pixels_per_m=viewer.zoom/r

func apply_camera() -> void:
	var r: float=radius_m()
	var viewer: Control=shell.research_view if is_research() else shell.view
	viewer.center=center_m/r;viewer.zoom=pixels_per_m*r
	viewer.queue_redraw()
