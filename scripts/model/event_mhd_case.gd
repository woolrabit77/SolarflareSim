extends RefCounted
## One audited observed driver -> official BATS-R-US inputs, with explicit clocks.
const Dataset=preload("res://scripts/model/research_dataset.gd")
const IO=preload("res://scripts/controller/data_io.gd")
const DRIVER="res://assets/research/event-driver-20230424.json"
const MANIFEST="res://assets/research/event-driver-20230424.manifest.json"
const TRACK="res://assets/research/event-mms1-trajectory.json"
var data: Dictionary={}
var track: Dictionary={}
var issue: String="사건 입력을 아직 읽지 않았습니다."
var driver_sha256: String=""

func load_bundle() -> String:
	var audit: Dictionary=IO.read_json(MANIFEST)
	if audit.has("error"):issue="실제 사건 입력 자료가 없습니다.";return issue
	if not audit.get("processed_sha256") is String or FileAccess.get_sha256(DRIVER)!=audit.processed_sha256:issue="사건 입력의 보존 해시가 맞지 않습니다.";return issue
	if not audit.get("trajectory_sha256") is String or FileAccess.get_sha256(TRACK)!=audit.trajectory_sha256:issue="실제 관측 궤도의 보존 해시가 맞지 않습니다.";return issue
	var candidate: Dictionary=IO.read_json(DRIVER)
	var trajectory: Dictionary=IO.read_json(TRACK)
	issue=load_data(candidate,trajectory)
	if issue.is_empty():driver_sha256=audit.processed_sha256
	return issue

func load_data(candidate: Dictionary,trajectory: Dictionary) -> String:
	issue=validate(candidate,trajectory)
	if not issue.is_empty():return issue
	data=candidate.duplicate(true);track=trajectory.duplicate(true)
	return ""

static func validate(candidate: Dictionary,trajectory: Dictionary) -> String:
	if candidate.get("schema","")!="solar-wind-driver/1" or not candidate.get("metadata") is Dictionary:return "사건 경계 입력 규약이 아닙니다."
	var m: Dictionary=candidate.metadata
	for key in ["title","event_id","source_url","source_sha256","source_revision","quality_policy","propagation_method","limitations"]:
		if not m.get(key) is String or m[key].is_empty():return "사건 경계 입력의 출처·품질 설명이 필요합니다: "+key
	if m.source_sha256.length()!=64 or not m.source_sha256.is_valid_hex_number():return "사건 원본 SHA256이 필요합니다."
	if m.get("coordinate","")!="GSM" or m.get("units","")!="SI" or m.get("time_basis","")!="bow_shock_nose_UTC" or m.get("reference_time_basis","")!="bow_shock_nose_UTC":return "원 bow-shock UTC·GSM·SI 기준을 구분하세요."
	for key in ["start_utc_s","evaluation_start_utc_s","end_utc_s","boundary_x_rp","reference_x_rp","radius_m","max_gap_s","electron_ion_temperature_ratio"]:
		if not Dataset.finite(m.get(key)):return "사건 시간·경계 설정이 유한하지 않습니다: "+key
	if m.start_utc_s>=m.evaluation_start_utc_s or m.evaluation_start_utc_s>=m.end_utc_s or m.end_utc_s-m.start_utc_s>86400:return "초기화·평가·종료 시각 순서가 올바르지 않습니다."
	if m.boundary_x_rp!=32.0 or m.radius_m!=6378000.0 or m.max_gap_s<=0 or m.max_gap_s>90 or m.electron_ion_temperature_ratio<0 or m.reference_x_rp<=0 or m.reference_x_rp>=32:return "고정된 지구 계산 경계·품질 조건과 다릅니다."
	if not candidate.get("rows") is Array or candidate.rows.size()<2 or candidate.rows.size()>10000:return "사건 경계 표본 수가 올바르지 않습니다."
	var previous: float=-INF
	var min_inward_speed: float=INF
	for row in candidate.rows:
		if not row is Dictionary or not Dataset.finite(row.get("utc_s")) or row.utc_s<=previous:return "경계 시각이 역전되거나 중복됐습니다."
		if is_finite(previous) and row.utc_s-previous>m.max_gap_s:return "긴 관측 공백을 가로질러 계산할 수 없습니다."
		previous=row.utc_s
		if row.get("valid")!=true or not Dataset.vector_ok(row.get("b_gsm_t")) or not Dataset.vector_ok(row.get("u_gsm_m_s")):return "품질을 통과한 실제 B·U 세 성분이 필요합니다."
		if not Dataset.finite(row.get("n_m3")) or not Dataset.finite(row.get("temperature_k")) or row.n_m3<=0 or row.temperature_k<=0 or row.u_gsm_m_s[0]>=-1000:return "밀도·온도·지구 방향 속도가 유효하지 않습니다."
		min_inward_speed=minf(min_inward_speed,-row.u_gsm_m_s[0])
	if candidate.rows[0].utc_s>m.start_utc_s or candidate.rows[-1].utc_s<m.end_utc_s:return "사건 경계 입력이 실행 전 구간을 덮지 않습니다."
	if candidate.rows[-1].utc_s<m.end_utc_s+(m.boundary_x_rp-m.reference_x_rp)*m.radius_m/min_inward_speed:return "상류 경계 전파에 필요한 뒤쪽 관측 시각이 부족합니다."
	if trajectory.get("coordinate","")!=Dataset.COORDINATE or trajectory.get("units","")!="SI" or trajectory.get("time_basis","")!="UTC" or not trajectory.get("rows") is Array or trajectory.rows.size()<2:return "같은 UTC·좌표의 실제 관측 궤도가 필요합니다."
	previous=-INF
	for row in trajectory.rows:
		if not row is Dictionary or not Dataset.finite(row.get("time_s")) or row.time_s<=previous or not Dataset.vector_ok(row.get("position_m")):return "실제 궤도 시각·위치가 유효하지 않습니다."
		if is_finite(previous) and row.time_s-previous>31:return "실제 궤도에 긴 공백이 있습니다."
		previous=row.time_s
	if trajectory.rows[0].time_s>m.start_utc_s or trajectory.rows[-1].time_s<m.end_utc_s:return "관측 궤도가 사건 실행 구간을 덮지 않습니다."
	return ""

func initial_state() -> Dictionary:
	var t: float=data.metadata.start_utc_s
	for i in range(1,data.rows.size()):
		if data.rows[i].utc_s<t:continue
		var a: Dictionary=data.rows[i-1];var b: Dictionary=data.rows[i]
		var f: float=(t-a.utc_s)/(b.utc_s-a.utc_s)
		var result: Dictionary={"n_m3":lerpf(a.n_m3,b.n_m3,f),"temperature_k":lerpf(a.temperature_k,b.temperature_k,f),"b_gsm_t":[],"u_gsm_m_s":[]}
		for key in ["b_gsm_t","u_gsm_m_s"]:
			for axis in range(3):result[key].append(lerpf(a[key][axis],b[key][axis],f))
		return result
	return {}

static func stamp_columns(time: float) -> String:
	var whole: int=int(floor(time));var milliseconds: int=int(round((time-whole)*1000))
	if milliseconds==1000:whole+=1;milliseconds=0
	var d: Dictionary=Time.get_datetime_dict_from_unix_time(whole)
	return "%04d %02d %02d %02d %02d %02d %03d" % [d.year,d.month,d.day,d.hour,d.minute,d.second,milliseconds]

func solar_wind_text() -> String:
	var output: String="#COOR\nGSM\n#SATELLITEXYZ\n%.12f\n0.0\n0.0\n#TIMEDELAY\n0.0\n#START\n" % data.metadata.reference_x_rp
	for row in data.rows:
		output+=stamp_columns(row.utc_s)
		for b in row.b_gsm_t:output+=" %.12f" % (b*1e9)
		for u in row.u_gsm_m_s:output+=" %.12f" % (u*1e-3)
		output+=" %.12f %.12f\n" % [row.n_m3*1e-6,row.temperature_k]
	return output

func trajectory_text() -> String:
	var output: String="#COOR\nGSM\n#START\n"
	for row in track.rows:
		# Proper local (-GSM X,GSM Z,GSM Y) -> native GSM, lengths in model RE.
		var p: Array=row.position_m
		output+=stamp_columns(row.time_s)+" %.12f %.12f %.12f\n" % [-p[0]/data.metadata.radius_m,p[2]/data.metadata.radius_m,p[1]/data.metadata.radius_m]
	return output

func parameter_text() -> String:
	var m: Dictionary=data.metadata;var s: Dictionary=initial_state()
	var d: Dictionary=Time.get_datetime_dict_from_unix_time(int(m.start_utc_s))
	var start: String="%d\n%d\n%d\n%d\n%d\n%d" % [d.year,d.month,d.day,d.hour,d.minute,d.second]
	var solar: String="%.12f\n%.12f" % [s.n_m3*1e-6,s.temperature_k]
	for key in ["u_gsm_m_s","b_gsm_t"]:
		for v in s[key]:solar+="\n%.12f" % (v*(1e-3 if key=="u_gsm_m_s" else 1e9))
	var template: String=FileAccess.get_file_as_string("res://assets/research/earth-event-20230424.in").replace("\r","")
	return template.replace("{{STARTTIME}}",start).replace("{{SOLARWIND}}",solar).replace("{{EVALUATION_OFFSET}}",str(m.evaluation_start_utc_s-m.start_utc_s)).replace("{{END_OFFSET}}",str(m.end_utc_s-m.start_utc_s)).replace("{{TE_TI}}",str(m.electron_ion_temperature_ratio))

func prepare(folder: String) -> Dictionary:
	var error: String=validate(data,track)
	if not error.is_empty():return {"error":error}
	if DirAccess.make_dir_recursive_absolute(folder.path_join("GM/IO2"))!=OK:return {"error":"관측기 출력 폴더를 만들 수 없습니다."}
	var inputs: Dictionary={"PARAM.in":parameter_text(),"IMF.dat":solar_wind_text(),"MMS1.dat":trajectory_text()}
	if inputs["PARAM.in"].is_empty() or inputs["PARAM.in"].contains("{{") or not inputs["PARAM.in"].contains("#END"):return {"error":"사건 계산 입력 양식이 없거나 완성되지 않았습니다."}
	var hashes: Dictionary={}
	for name in inputs:
		var file:=FileAccess.open(folder.path_join(name),FileAccess.WRITE)
		if file==null:return {"error":"사건 입력을 저장할 수 없습니다: "+name}
		file.store_string(inputs[name]);file.flush()
		var saved: bool=file.get_error()==OK;file.close()
		if not saved:return {"error":"사건 입력 저장 실패: "+name}
		hashes[name]=FileAccess.get_sha256(folder.path_join(name))
	var info: Dictionary={"schema":"solar-wind-mhd-job/1","case_kind":"observed_event","event_id":data.metadata.event_id,"start_utc_s":data.metadata.start_utc_s,"evaluation_start_utc_s":data.metadata.evaluation_start_utc_s,"end_utc_s":data.metadata.end_utc_s,"title":"직접 계산 · 2023-04-24 실측 태양풍","driver_metadata":data.metadata.duplicate(true),"driver_sha256":driver_sha256,"input_sha256":hashes,"steady_iterations":1200,"second_order_cfl":0.2,"output_interval_s":60,"limitations":"실측 입력의 거친 3D 이상 MHD. 최소 0.8 RE·내부 2.5 RE, Rusanov/minmod·CFL 0.2·Boris c=0.02c. 동적 사전 조건화와 정상 반복은 수렴 보장이 아닙니다. 공개 GAMERA와 다른 해석기·원 OMNI 입력이며 동일 수치모델이 아닙니다. 전리권·RCM·국소 위성 차폐 없음."}
	error=IO.write_json(folder.path_join("event-job.json"),info)
	if not error.is_empty():return {"error":error}
	error=IO.write_json(folder.path_join("event-driver.json"),data)
	if not error.is_empty():return {"error":error}
	error=IO.write_json(folder.path_join("observer-track.json"),track)
	return {"error":error,"job":info}
