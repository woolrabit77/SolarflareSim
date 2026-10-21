extends VBoxContainer
const Event=preload("res://scripts/model/matched_event.gd")
const EventCase=preload("res://scripts/model/event_mhd_case.gd")
var observed_case:=EventCase.new()
var case_options: OptionButton
var case_description: Label
var event_result_path: String=""
var shell: Control
var event:=Event.new()
var plot: Control
var stats: Label
var source: Label
var job: Node
var job_status: Label
var start_button: Button
var cancel_button: Button
var log_label: Label
var log_clock: float=0
var load_task: int=-1
var load_job: RefCounted
var load_revision: int=-1
var queued_load_path: String=""
var queued_load_revision: int=-1
var compute_revision: int=-1
var completed_dataset: RefCounted
var completed_path: String=""
var open_completed_button: Button
var driver_event:=Event.new()
var driver_plot: Control
var driver_stats: Label
var driver_source: Label

func _ready() -> void:
	var public_section:=VBoxContainer.new()
	shell.button(self,"공개 GAMERA 비교 · 10:01–10:20 펼치기",func():public_section.visible=not public_section.visible)
	add_child(public_section);public_section.hide()
	shell.label(public_section,"공개 GAMERA · 같은 시각·위치의 관측",16)
	shell.note(public_section,"2023년 4월 24일 MMS1의 실제 위치·시각에서 GAMERA 원 셀을 추출했습니다. 곡선을 맞추기 위한 시간·진폭 보정은 하지 않았습니다.")
	var error: String=event.load_path("res://assets/research/matched-20230424.json")
	if not error.is_empty():shell.note(self,error);return
	plot=preload("res://scripts/view/matched_event_plot.gd").new();plot.event=event
	shell.option(public_section,["총장 |B| · nT","태양 반대 Bx · nT","북쪽 By · nT","옆쪽 Bz · nT"],func(value):
		plot.metric=["b","bx","by","bz"][["총장 |B| · nT","태양 반대 Bx · nT","북쪽 By · nT","옆쪽 Bz · nT"].find(value)]
		plot.queue_redraw();update_statistics()
	)
	public_section.add_child(plot)
	stats=shell.note(public_section,"");update_statistics()
	shell.note(public_section,"Bx,By,Bz는 앱 좌표 (−GSM X, GSM Z, GSM Y)입니다. 기존 기본장은 사건별 입력이 없는 고정 쌍극자+IMF이므로 같은 조건의 모델 성능 비교가 아닙니다.")
	var actions:=HFlowContainer.new();public_section.add_child(actions)
	shell.button(actions,"3D 장 · MMS1 궤도 보기",open_matched_case)
	shell.button(actions,"비교 CSV·JSON 저장",export_comparison)
	source=shell.note(public_section,event.metadata.limitations+"\n표본: 품질 0 FGM 벡터를 실제 저장시각 ±30 s로 평균. 총장은 평균 벡터의 크기. FPI 밀도·속도는 품질 조건을 통과한 표본이 없어 비교하지 않습니다.\n원 곡선은 정량 비교용이며 화면 표시 격자에서 재추출하지 않습니다.")
	shell.label(self,"직접 3D 계산 · 실제 입력 / 통제 실험",16)
	shell.note(self,"공식 BATS-R-US가 유체와 자기장을 함께 진화시킵니다. CPU 최대 4코어로 화면과 별도로 계산합니다. 탐색용 124,000셀·최소 0.8 RE·내부 2.5 RE·제한 광속 0.02c이며, 지표 도달률이나 위성 인공장 차폐 검증이 아닙니다.")
	job=preload("res://scripts/controller/mhd_job.gd").new();add_child(job)
	observed_case.load_bundle()
	case_options=shell.option(self,["실측 태양풍 · 2023-04-24","기존 동압 통제 실험"],func(_value):refresh_case())
	case_description=shell.note(self,"")
	var run_actions:=HFlowContainer.new();add_child(run_actions)
	start_button=shell.button(run_actions,"3D 계산 시작",func():
		if case_options.selected==0:clear_event_comparison("새 실측 입력 계산 중 · 완료 전 정확도 지표를 표시하지 않습니다.")
		var issue: String=job.start(observed_case if case_options.selected==0 else null)
		if not issue.is_empty():
			shell.set_status(issue,true)
			if case_options.selected==0:clear_event_comparison("새 계산을 시작하지 못했습니다.",issue)
		else:
			compute_revision=shell.research_player.revision
			completed_dataset=null;completed_path="";open_completed_button.disabled=true
	)
	cancel_button=shell.button(run_actions,"계산 중단",job.cancel);cancel_button.disabled=true
	open_completed_button=shell.button(run_actions,"계산 결과 열기",func():
		if completed_dataset!=null:
			publish_dataset(completed_dataset)
			shell.set_status("3D 계산 결과 · 저장: "+completed_path)
	)
	open_completed_button.disabled=true
	shell.button(run_actions,"저장된 동압 실험 보기",open_pressure_case)
	shell.button(run_actions,"실측 입력 결과 보기",open_event_case)
	job_status=shell.note(self,job.message)
	log_label=shell.note(self,"");log_label.add_theme_font_size_override("font_size",10)
	job.changed.connect(func():
		job_status.text=job.message
		if job.state in ["failed","cancelled"]:
			shell.set_status(job.message,job.state=="failed")
			if job.case_info.get("case_kind","")=="observed_event":clear_event_comparison("새 사건 계산이 완료되지 않아 정확도 지표가 없습니다.",job.message)
		refresh_case()
		cancel_button.disabled=not job.state in ["solving","converting"]
	)
	job.completed.connect(func(dataset,path):
		# Parsing, validation and serialization completed on the worker thread.
		completed_dataset=dataset;completed_path=path;open_completed_button.disabled=false
		if dataset.metadata.get("case_kind","")=="observed_event":
			event_result_path=path
			if job.parser.result.has("comparison_path"):show_event_comparison(job.parser.result.comparison_path)
			else:
				clear_event_comparison("이번 실행 관측 비교를 만들지 못했습니다.",job.parser.result.get("comparison_error","공식 관측기 출력이 없습니다."))
		if compute_revision==shell.research_player.revision:
			publish_dataset(dataset)
			shell.set_status("3D 계산 완료 · 결과 저장: "+path)
		else:shell.set_status("3D 계산 완료 · 현재 화면을 유지합니다. '계산 결과 열기'로 볼 수 있습니다.")
	)
	build_event_comparison()
	refresh_case()

func build_event_comparison() -> void:
	shell.label(self,"새 사건 계산 · 같은 궤도의 실측 비교",16)
	shell.note(self,"09:40–09:47 UTC의 MMS1 자기장과 직접 계산을 비교합니다. 위 GAMERA 그래프의 10:01–10:20과 다른 구간입니다.")
	driver_plot=preload("res://scripts/view/matched_event_plot.gd").new();driver_plot.event=driver_event
	shell.option(self,["총장 |B| · nT","태양 반대 Bx · nT","북쪽 By · nT","옆쪽 Bz · nT"],func(value):
		driver_plot.metric=["b","bx","by","bz"][["총장 |B| · nT","태양 반대 Bx · nT","북쪽 By · nT","옆쪽 Bz · nT"].find(value)]
		driver_plot.queue_redraw();update_driver_statistics()
	)
	add_child(driver_plot);driver_stats=shell.note(self,"");driver_source=shell.note(self,"")
	shell.button(self,"이 비교 CSV·JSON 저장",func():
		if driver_event.rows.is_empty():shell.set_status("완료된 실제 사건 비교가 필요합니다.",true);return
		var base: String=ProjectSettings.globalize_path("user://exports/MMS1-direct-MHD-"+Time.get_datetime_string_from_system().replace(":","-"))
		DirAccess.make_dir_recursive_absolute(base.get_base_dir())
		var issue: String=driver_event.export_to(base)
		shell.set_status("실측 입력 비교 저장: "+base if issue.is_empty() else issue,not issue.is_empty())
	)
	show_event_comparison("res://assets/research/event-comparison-20230424.json")

func show_event_comparison(path: String) -> void:
	var candidate:=Event.new()
	var issue: String=candidate.load_path(path) if FileAccess.file_exists(path) else "실측 입력 계산과 대조 계산이 완료되면 비교를 표시합니다."
	if not issue.is_empty():clear_event_comparison(issue);return
	driver_event=candidate;driver_plot.event=driver_event
	driver_plot.show();driver_plot.queue_redraw();update_driver_statistics()
	driver_source.text="실제 관측과 계산을 같은 60초 구간으로 평균했습니다. 계산 값은 화면 격자가 아닌 실제 MMS1 궤도의 원 해석기 출력이며, 곡선에 시간·진폭 보정을 하지 않았습니다.\n"+driver_event.metadata.limitations

func clear_event_comparison(issue: String,detail: String="") -> void:
	driver_event=Event.new();driver_plot.event=driver_event;driver_plot.hide()
	driver_stats.text=issue;driver_source.text=detail

func update_driver_statistics() -> void:
	if driver_stats==null:return
	if driver_event.rows.is_empty():driver_stats.text="유효 비교 표본 없음";return
	var current: Dictionary=driver_event.statistics(driver_plot.metric)
	var control: Dictionary=driver_event.statistics(driver_plot.metric,"baseline")
	if current.n==0 or control.n==0:driver_stats.text="유효 비교 표본 없음";return
	driver_stats.text="유효 %d쌍 · %s\n실측 입력 MHD  편향 %.2f · MAE %.2f · RMSE %.2f\n일정 입력 MHD  편향 %.2f · MAE %.2f · RMSE %.2f\n짧은 구간의 관측 오차이며 전체 정확도 백분율이 아닙니다." % [current.n,current.unit,current.bias,current.mae,current.rmse,control.bias,control.mae,control.rmse]

func refresh_case() -> void:
	if start_button==null:return
	var observed: bool=case_options.selected==0
	start_button.text="실측 입력으로 계산" if observed else "동압 실험 계산"
	start_button.disabled=job.state in ["solving","converting","loading"] or (observed and not observed_case.issue.is_empty())
	if observed:
		case_description.text="09:27–09:52 UTC의 실제 제공 입력 26개 · 09:27부터 계산, 09:40–09:48 평가. 빈 입력은 만들지 않습니다. BSN 기준 원 시각 → 고정 참조면 30 RE → 상류 경계 32 RE 전파, L1 중복 지연 없음.\n원래 08:00–10:20 구간은 44개 플라스마 결측으로 실행하지 않습니다. 아카이브 사본의 원 CDF 품질 변수는 미제공이며, 13분 사전 조건화·고정 평면 근사가 남습니다."
		if not observed_case.issue.is_empty():case_description.text+="\n"+observed_case.issue
	else:case_description.text="기존 일정 속도·IMF와 밀도 5→20 cm⁻³의 동압 통제 실험. 1,200회 정상 반복 뒤 물리 시간 20분, 3분에 밀도 증가. 속도 400 km/s·IMF Bz −5 nT 고정. 실제 사건 입력·비교 그래프의 일정 입력 대조 계산과 구별합니다."

func open_event_case() -> void:
	var path: String=event_result_path if not event_result_path.is_empty() else "res://assets/research/earth-event-20230424.json"
	if not FileAccess.file_exists(path):shell.set_status("실측 입력 계산 완료 후 결과를 열 수 있습니다.",true);return
	show_event_comparison("res://assets/research/event-comparison-20230424.json" if event_result_path.is_empty() else path.get_base_dir().path_join("observation-comparison.json"))
	queue_saved(path)

func update_statistics() -> void:
	var m: Dictionary=event.statistics(plot.metric)
	var old: Dictionary=event.statistics(plot.metric,"baseline")
	if m.n==0:stats.text="유효 비교 표본 없음";return
	stats.text="유효 %d쌍 · 단위 %s\nGAMERA  편향 %.2f · MAE %.2f · RMSE %.2f\n기존 기본장  편향 %.2f · MAE %.2f · RMSE %.2f" % [m.n,m.unit,m.bias,m.mae,m.rmse,old.bias,old.mae,old.rmse]

func open_matched_case() -> void:
	shell.research_panel.open_data("res://assets/research/mhd-20230424.json")
	var issue: String=shell.research_player.load_track("res://assets/research/mms1-20230424-track.json")
	if not issue.is_empty():shell.set_status(issue,true);return
	shell.research_panel.show_current_data()
	shell.research_panel.show_magnetic_comparison_range()
	shell.set_status("같은 사건 3D 장 · MMS1 실제 궤도. 비교 그래프는 원 셀 추출이며 화면 관측점은 표시 격자 표본입니다.")

func open_pressure_case() -> void:
	queue_saved("res://assets/research/earth-pressure-pulse.json")

func queue_saved(path: String) -> void:
	shell.research_player.revision+=1
	if load_task>=0:
		queued_load_path=path
		queued_load_revision=shell.research_player.revision
		return
	begin_load(path)

func begin_load(path: String) -> void:
	load_job=preload("res://scripts/controller/research_load_job.gd").new()
	load_revision=shell.research_player.revision
	load_task=WorkerThreadPool.add_task(load_job.load_path.bind(path),false,"Saved MHD dataset")
	shell.set_status("저장된 3D 시간열을 읽는 중 · 화면 조작을 계속할 수 있습니다.")

func publish_dataset(dataset: RefCounted) -> void:
	shell.research_player.dataset=dataset;shell.research_player.time=dataset.times[0]
	shell.research_player.running=false;shell.research_player.track=[];shell.research_player.revision+=1
	shell.research_player.probe_label="가상 관측기"
	if dataset.metadata.get("case_kind","")=="observed_event":
		var path: String=dataset.metadata.get("observer_track_path",EventCase.TRACK)
		if not FileAccess.file_exists(path):path=EventCase.TRACK
		var issue: String=shell.research_player.load_track(path)
		if not issue.is_empty():shell.set_status(issue,true)
	shell.research_panel.show_current_data()
	shell.research_panel.show_magnetic_comparison_range()

func export_comparison() -> void:
	var folder: String=ProjectSettings.globalize_path("user://exports")
	DirAccess.make_dir_recursive_absolute(folder)
	var base: String=folder.path_join("MMS1-GAMERA-20230424-"+Time.get_datetime_string_from_system().replace(":","-"))
	var issue: String=event.export_to(base)
	shell.set_status("실측 비교 저장: "+base if issue.is_empty() else issue,not issue.is_empty())

func _process(delta: float) -> void:
	if load_task>=0 and WorkerThreadPool.is_task_completed(load_task):
		WorkerThreadPool.wait_for_task_completion(load_task);load_task=-1
		if not queued_load_path.is_empty() and queued_load_revision==shell.research_player.revision:
			var path: String=queued_load_path;queued_load_path="";begin_load(path)
		elif load_revision==shell.research_player.revision:
			if not load_job.error.is_empty():shell.set_status(load_job.error,true)
			else:publish_dataset(load_job.dataset)
		if load_task<0:load_job=null;queued_load_path=""
	if job==null or not is_visible_in_tree():return
	log_clock+=delta
	if log_clock<1.0:return
	log_clock=0
	if job.state in ["solving","converting","failed"]:
		log_label.text=job.describe_progress(job.log_tail(),job.case_info) if job.state=="solving" else ("계산 기록 폴더: "+job.folder if job.state=="failed" else "완료된 시간열을 화면 자료로 준비하고 있습니다.")

func _exit_tree() -> void:
	if load_task>=0:WorkerThreadPool.wait_for_task_completion(load_task)
