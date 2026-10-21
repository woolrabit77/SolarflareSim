extends VBoxContainer
var shell: Control
var player: RefCounted
var viewer: Control
var source_label: Label
var readout: Label
var timeline: HSlider
var import_dialog: FileDialog
var open_kind: String="dataset"
var sync: bool=false
var last_probe: String=""
var probe_spins: Array=[]
var probe_plot: Control
var quantity_options: OptionButton
var automatic_range_check: CheckBox
var range_low: SpinBox
var range_high: SpinBox

func _ready() -> void:
	shell.label(self,"실제 관측 · 외부 3D 해석",16)
	shell.note(self,"관측 입력, 사전계산 MHD 결과, 시험 입자 실험을 구분합니다. 아래 버튼으로 전환하며 현재 시험 입자 상태는 보존합니다.")
	var actions:=HFlowContainer.new()
	add_child(actions)
	shell.button(actions,"OMNI 사건 보기",open_data.bind("res://assets/research/omni-event.json"))
	shell.button(actions,"3D MHD 사례 보기",open_data.bind("res://assets/research/mhd-case.json"))
	shell.button(actions,"재생 JSON 열기",choose_file.bind("dataset"))
	shell.button(actions,"시험 입자 실험으로",func():shell.set_research_active(false))
	source_label=shell.note(self,"자료를 선택하면 제품·좌표·시각·품질·출처를 표시합니다.")
	timeline=HSlider.new()
	timeline.step=0
	timeline.custom_minimum_size.y=26
	timeline.value_changed.connect(func(value):if not sync and player.dataset!=null:player.running=false;player.seek(value))
	add_child(timeline)
	readout=shell.note(self,"")
	shell.note(self,"재생·정지는 아래 버튼, 배속은 관측·시간 분류를 사용합니다. 정상상태 단일 결과는 시간 진화가 없습니다.")
	quantity_options=shell.option(self,["밀도 cm⁻³","속도 km/s","압력 nPa","자기장 nT","전류 µA/m²"],func(value):viewer.field={"밀도 cm⁻³":"n_m3","속도 km/s":"speed","압력 nPa":"p_pa","자기장 nT":"b","전류 µA/m²":"j"}[value])
	var planes: OptionButton=shell.option(self,["태양–북쪽 단면 (xy)","태양–옆쪽 단면 (xz)","북쪽–옆쪽 단면 (yz)"],func(value):viewer.plane=["북쪽–옆쪽 단면 (yz)","태양–옆쪽 단면 (xz)","태양–북쪽 단면 (xy)"].find(value);viewer.fit())
	planes.select(0)
	var slice_row: HBoxContainer=shell.row(self)
	shell.label(slice_row,"단면 위치",12)
	slice_row.add_child(shell.simple_spin(-100,100,0.1,0,"Rp",func(value):viewer.offset_r=value))
	shell.button(slice_row,"화면 맞춤",viewer.fit)
	var lines: HBoxContainer=shell.row(self)
	shell.label(lines,"유선 수",12)
	var slider:=HSlider.new()
	slider.min_value=8;slider.max_value=64;slider.step=8;slider.value=24
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(value):viewer.density=int(value))
	lines.add_child(slider)
	var magnetic:=CheckBox.new()
	magnetic.text="해석된 B 자력선"
	magnetic.button_pressed=true
	magnetic.toggled.connect(func(value):viewer.show_magnetic=value)
	add_child(magnetic)
	var ranges: HFlowContainer=HFlowContainer.new()
	add_child(ranges)
	automatic_range_check=CheckBox.new()
	automatic_range_check.text="색 범위 자동"
	automatic_range_check.button_pressed=true
	automatic_range_check.toggled.connect(func(value):viewer.automatic_range=value)
	ranges.add_child(automatic_range_check)
	range_low=shell.simple_spin(0,1e9,0,0.1,"최소",func(value):viewer.low=value)
	range_high=shell.simple_spin(1e-12,1e12,0,30,"최대",func(value):viewer.high=value)
	ranges.add_child(range_low);ranges.add_child(range_high)
	shell.note(self,"색 범위는 선택한 물리량의 표시 단위입니다. 금색 선은 한 시각의 3D 속도장 유선이며 입자 경로나 차폐율이 아닙니다.")
	shell.label(self,"가상 관측기 · 3D 위치",14)
	var position: HFlowContainer=HFlowContainer.new()
	add_child(position)
	for a in range(3):
		var spin: SpinBox=shell.simple_spin(-200,200,0.1,-6.0 if a==0 else 0.0,["x Rp","y Rp","z Rp"][a],func(value):
			player.probe[a]=value*float(player.dataset.metadata.radius_m if player.dataset!=null and player.dataset.kind=="mhd" else 6.371e6)
			player.track=[]
			player.probe_label="가상 관측기"
			player.revision+=1
		)
		probe_spins.append(spin)
		position.add_child(spin)
	shell.button(position,"3D 궤도 JSON",choose_file.bind("track"))
	shell.button(position,"관측 CSV·JSON 저장",export_probe)
	probe_plot=preload("res://scripts/view/research_probe_plot.gd").new()
	probe_plot.player=player
	probe_plot.viewer=viewer
	add_child(probe_plot)
	# Display controls live once in the common workspace; retain import/provenance tools.
	for item in [quantity_options,planes,slice_row,lines,magnetic,ranges,probe_plot]:item.hide()
	shell.note(self,"고정점 또는 시간에 따른 3D 궤도를 사용합니다. 궤도의 시간·좌표 기준은 자료와 같아야 하며 범위 밖을 연장하지 않습니다. 위성의 인공 자기장을 더하거나 결과를 재계산하지 않습니다.")
	import_dialog=FileDialog.new()
	import_dialog.access=FileDialog.ACCESS_FILESYSTEM
	import_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	import_dialog.filters=PackedStringArray(["*.json ; 변환된 재생 자료 / 3D 궤도"])
	import_dialog.file_selected.connect(func(path):
		if open_kind=="dataset":open_data(path)
		else:
			var error: String=player.load_track(path)
			shell.set_status("가상 관측 궤도 적용" if error.is_empty() else error,not error.is_empty())
	)
	shell.add_child(import_dialog)

func choose_file(kind: String) -> void:
	open_kind=kind
	import_dialog.popup_centered_ratio(0.65)

func show_magnetic_comparison_range() -> void:
	if shell.workspace!=null:
		shell.workspace.select_quantity("b")
		return
	# One shared nT scale makes compression visible across saved frames.
	viewer.field="b";viewer.automatic_range=false;viewer.low=0.0;viewer.high=100.0
	quantity_options.select(3)
	automatic_range_check.set_pressed_no_signal(false)
	range_low.value=0.0;range_high.value=100.0

func open_data(path: String) -> void:
	var error: String=player.open(path)
	if not error.is_empty():shell.set_status(error,true);return
	show_current_data()

func show_current_data() -> void:
	shell.set_research_active(true)
	viewer.texture=null;viewer.velocity_lines=[];viewer.magnetic_lines=[];viewer.path_lines=[]
	var m: Dictionary=player.dataset.metadata
	source_label.text=m.title+"\n"+m.limitations+"\n좌표: 태양 −x / 북쪽 +y (GSM → −X,Z,Y) · SI\n시간 기준: "+m.time_basis+"\n출처: "+m.source_url+"\nSHA256: "+m.source_sha256.substr(0,16)+"…\n해시 범위: "+str(m.get("hash_scope",m.get("source_hash_scope","원본 파일")))
	var derived: Array=m.get("derived_fields",[])
	quantity_options.set_item_disabled(4,derived.has("jx"))
	if derived.has("jx") and viewer.field=="j":quantity_options.select(0);viewer.field="n_m3"
	if derived.has("jx"):source_label.text+="\n이 자료의 전류는 표시 격자에서 유도한 값이므로 물리량 선택에서 제외했습니다."
	if player.dataset.kind=="observations":source_label.text+="\n원본 간격: %d초 · 추가 지연: 0초" % int(m.cadence_s)
	else:
		source_label.text+="\n표시 격자: %d × %d × %d · 원본과 구별" % [player.dataset.shape.x,player.dataset.shape.y,player.dataset.shape.z]
		source_label.text+="\n표시 격자 div B 진단: "+str(m.get("display_grid_median_abs_divB_dx_over_B","제공되지 않음"))+" (원 해석기 검증 아님)"
	sync=true
	timeline.min_value=player.start_time()
	timeline.max_value=maxf(player.end_time(),timeline.min_value+0.001)
	timeline.value=player.time
	sync=false
	viewer.cache_key=""
	if shell.workspace!=null:shell.workspace.source_changed()
	else:viewer.fit()
	shell.set_status("관측 입력 재생 · 자기권 반응을 계산한 결과가 아닙니다." if player.dataset.kind=="observations" else "3D MHD 결과 · 내부 경계 밖의 장을 표시합니다. 위성 인공장은 이 결과에 포함하지 않습니다.")

func refresh() -> void:
	if player.dataset==null:return
	sync=true
	timeline.min_value=player.start_time()
	timeline.max_value=maxf(player.end_time(),timeline.min_value+0.001)
	timeline.value=player.time
	sync=false
	var dataset: RefCounted=player.dataset
	if is_visible_in_tree():probe_plot.refresh()
	if dataset.kind=="observations":
		readout.text=Time.get_datetime_string_from_unix_time(int(player.time))+" UTC · "+("자료 없음" if dataset.observation_at(player.time).is_empty() else "유효 관측")
	else:
		readout.text=("정상상태 장 고정 · 관측기 시각 %.3f s" % player.time if not player.track.is_empty() else "정상상태 단일 결과 · 시간 진화 없음") if dataset.metadata.time_basis=="steady_state" else "재생 커서 %.3f s · 저장된 장 %.3f s · %d/%d" % [player.time,player.field_time(player.time),dataset.index_at(player.time)+1,dataset.times.size()]

func export_probe() -> void:
	var folder: String=ProjectSettings.globalize_path("user://exports")
	DirAccess.make_dir_recursive_absolute(folder)
	var base: String=folder.path_join("virtual-observer-"+Time.get_datetime_string_from_system().replace(":","-"))
	var error: String=player.export_probe(base)
	shell.set_status("가상 관측 저장: "+base if error.is_empty() else error,not error.is_empty())
