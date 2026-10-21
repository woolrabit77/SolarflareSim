extends Node
## One external compute process; rendering and parsing never wait on the UI thread.
signal changed
signal completed(dataset: RefCounted,path: String)
var folder: String=""
var state: String="idle"
var message: String="계산 전 · CPU 3D MHD"
var pid: int=-1
var task: int=-1
var parser: RefCounted
var elapsed: float=0
var last_status: String=""
var case_info: Dictionary={}

func executable(name: String) -> String:
	var exported: bool=OS.has_feature("template")
	var root: String=OS.get_executable_path().get_base_dir() if exported else ProjectSettings.globalize_path("res://")
	return root.path_join("mhd/"+name) if exported else root.path_join("native/mhd/"+name)

func start(event_case: RefCounted=null) -> String:
	if state in ["solving","converting","loading"]:return "이미 MHD 계산이 진행 중입니다."
	for name in ["mhd_launcher.exe","BATSRUS.exe","PostIDL.exe"]:
		if not FileAccess.file_exists(executable(name)):return "3D 계산기가 없습니다: "+name
	folder=ProjectSettings.globalize_path("user://mhd-jobs/"+Time.get_datetime_string_from_system().replace(":","-")+"-"+str(Time.get_ticks_msec()))
	DirAccess.make_dir_recursive_absolute(folder)
	case_info={}
	if event_case!=null:
		var prepared: Dictionary=event_case.prepare(folder)
		if not prepared.error.is_empty():return prepared.error
		case_info=prepared.job
	else:
		var output:=FileAccess.open(folder.path_join("PARAM.in"),FileAccess.WRITE)
		if output==null:return "MHD 작업 폴더를 만들 수 없습니다."
		output.store_string(FileAccess.get_file_as_string("res://assets/research/earth-pressure-pulse.in"));output.close()
	pid=OS.create_process(executable("mhd_launcher.exe"),PackedStringArray([folder,executable("BATSRUS.exe"),executable("PostIDL.exe")]),false)
	if pid<0:return "MHD 프로세스를 시작할 수 없습니다."
	state="solving";message="실측 입력 · 초기 정상 반복 → 사전 조건화 → UTC 사건 계산 중" if not case_info.is_empty() else "초기 정상 반복 → 실제 20분 동압 실험 계산 중";elapsed=0;last_status="";changed.emit()
	return ""

func cancel() -> void:
	if not state in ["solving","converting"]:return
	var marker:=FileAccess.open(folder.path_join("cancel.request"),FileAccess.WRITE)
	if marker!=null:marker.store_string("cancel")
	message="계산 중단 요청 중";changed.emit()

func _process(delta: float) -> void:
	if task>=0:
		if not WorkerThreadPool.is_task_completed(task):return
		WorkerThreadPool.wait_for_task_completion(task);task=-1
		if not parser.result.error.is_empty():state="failed";message=parser.result.error
		else:state="complete";message="계산 완료 · 실제 시간열 준비됨";completed.emit(parser.result.dataset,parser.result.path)
		changed.emit();return
	if not state in ["solving","converting"]:return
	elapsed+=delta
	if elapsed<0.5:return
	elapsed=0
	var raw: String=FileAccess.get_file_as_string(folder.path_join("status.json")) if FileAccess.file_exists(folder.path_join("status.json")) else ""
	if raw!=last_status and not raw.is_empty():
		last_status=raw
		var s: Variant=JSON.parse_string(raw)
		if s is Dictionary:
			state=s.state
			message={"solving":"3D 초기화·물리 시간 적분 중","converting":"완료된 출력 변환 중 · %d개" % s.frames,"cancelled":"계산 중단 · 원 결과 보존","failed":"계산 실패 · 원 로그를 확인하세요","complete":"출력을 읽는 중"}.get(state,state)
			if state=="complete":
				state="loading";parser=preload("res://scripts/controller/mhd_completion_job.gd").new()
				task=WorkerThreadPool.add_task(parser.convert.bind(folder),false,"MHD completed output")
			changed.emit()
	if state in ["solving","converting"] and not OS.is_process_running(pid):
		# Status is atomically published before process exit. Consume it next tick
		# if it changed since the read above; otherwise report an interrupted worker.
		if FileAccess.get_file_as_string(folder.path_join("status.json"))==last_status:
			state="failed";message="계산기가 예기치 않게 종료됐습니다. 작업 로그를 확인하세요.";changed.emit()

func log_tail() -> String:
	var file:=FileAccess.open(folder.path_join("solver.log"),FileAccess.READ)
	if file==null:return ""
	file.seek(maxi(0,file.get_length()-4000))
	return file.get_buffer(file.get_length()-file.get_position()).get_string_from_utf8()

static func describe_progress(log_text: String,info: Dictionary={}) -> String:
	var expression:=RegEx.new()
	expression.compile("at N\\s*=\\s*(\\d+)(?:\\s*\\(\\s*([0-9.Ee+-]+)\\s*s\\))?")
	var matches: Array[RegExMatch]=expression.search_all(log_text)
	if matches.is_empty():return "격자와 지구 경계를 준비하는 중입니다."
	var latest: RegExMatch=matches[-1]
	if latest.get_string(2).is_empty():return "초기 정상 반복 %s / 1,200회 · 실제 물리 시간은 아직 0초입니다." % latest.get_string(1)
	var seconds: float=latest.get_string(2).to_float()
	if not info.is_empty():
		var utc: String=Time.get_datetime_string_from_unix_time(int(info.start_utc_s+seconds))+" UTC"
		return utc+" · "+("사전 조건화" if info.start_utc_s+seconds<info.evaluation_start_utc_s else "관측 평가 구간")+" · 실측 상류 시간열"
	return "계산한 물리 시간 %02d:%02d / 20:00 · %s" % [int(seconds)/60,int(seconds)%60,"상류 밀도 20 cm⁻³" if seconds>=180 else "상류 밀도 5 cm⁻³"]

func _exit_tree() -> void:
	cancel()
	if task>=0:WorkerThreadPool.wait_for_task_completion(task)
