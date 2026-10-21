extends RefCounted
## Official native AMR satellite output, never sampled from the display mesh.
const Dataset=preload("res://scripts/model/research_dataset.gd")
const Output=preload("res://scripts/model/mhd_output.gd")
const IO=preload("res://scripts/controller/data_io.gd")
const REFERENCE="res://assets/research/event-observations-20230424.json"
const CONTROL="res://assets/research/event-constant-observer-20230424.json"

static func conditions_hash(params: String,orbit_hash: String) -> String:
	# Only upstream forcing may differ in this specific paired experiment.
	# Preserve all grid/body/axis/time/scheme/output settings, including CFL.
	var retained: PackedStringArray=[];var ignored: bool=false
	for raw_line in params.replace("\r","").split("\n"):
		var line: String=raw_line.split("\t")[0].strip_edges()
		if line.is_empty():continue
		if line.begins_with("#"):ignored=line in ["#DESCRIPTION","#SOLARWIND","#SOLARWINDFILE"]
		if not ignored:retained.append(line)
	return ("\n".join(retained)+"\n"+orbit_hash+"\n"+Output.REVISION).sha256_text()

static func read_completed(folder: String) -> Dictionary:
	if not FileAccess.file_exists(folder.path_join("BATSRUS.SUCCESS")):return {"error":"정상 완료된 해석기 결과만 관측과 비교합니다."}
	var info: Dictionary=IO.read_json(folder.path_join("event-job.json"))
	if info.get("schema","")!="solar-wind-mhd-job/1" or not info.get("input_sha256") is Dictionary:return {"error":"관측기 출력의 계산 출처가 없습니다."}
	if not Dataset.finite(info.get("start_utc_s")) or not info.get("event_id") is String or not info.get("case_kind","") in ["observed_event","constant_control"]:return {"error":"관측기 출력의 사건·시작 UTC·모델 구분이 필요합니다."}
	for name in ["PARAM.in","IMF.dat","MMS1.dat"]:
		var expected: Variant=info.input_sha256.get(name)
		if not expected is String or expected.length()!=64 or not expected.is_valid_hex_number() or FileAccess.get_sha256(folder.path_join(name))!=expected:return {"error":"관측기 계산 입력 해시 불일치: "+name}
	var params: String=FileAccess.get_file_as_string(folder.path_join("PARAM.in")).replace("\r","")
	if not params.contains("MHD date time GSM"):return {"error":"고정된 공식 GSM 관측기 출력 형식이 아닙니다."}
	var paths: Array=[]
	for name in DirAccess.get_files_at(folder.path_join("GM/IO2")):
		if name.begins_with("sat_MMS1_") and name.ends_with(".sat"):paths.append(name)
	if paths.size()!=1:return {"error":"MMS1 공식 관측기 출력이 하나여야 합니다."}
	var path: String=folder.path_join("GM/IO2").path_join(paths[0])
	var result: Dictionary=read_satellite(FileAccess.get_file_as_string(path),info.start_utc_s)
	if not result.error.is_empty():return result
	result["metadata"]={"source_url":"https://github.com/SWMFsoftware/BATSRUS/tree/"+Output.REVISION,"source_sha256":FileAccess.get_sha256(path),"hash_scope":"Complete official native AMR satellite output bytes; not the display grid or solver source archive","event_id":info.event_id,"input_sha256":info.input_sha256,"case_kind":info.case_kind,"second_order_cfl":info.get("second_order_cfl",0.6),"conditions_sha256":conditions_hash(params,info.input_sha256["MMS1.dat"]),"source_file":paths[0],"job":info}
	return result

static func read_satellite(raw: String,start_utc: float) -> Dictionary:
	var lines: PackedStringArray=raw.replace("\r","").split("\n",false)
	if lines.size()<4 or lines[1].strip_edges()!="year mo dy hr mn sc msc t X Y Z Rho Ux Uy Uz Bx By Bz P jx jy jz":return {"error":"공식 MHD 관측기 열과 다릅니다."}
	var rows: Array=[];var previous: float=-INF
	for line in lines.slice(2):
		var tokens: PackedStringArray=line.replace("\t"," ").strip_edges().split(" ",false)
		for token in tokens:
			if not token.is_valid_float():return {"error":"관측기 출력의 수치가 올바른 숫자 형식이 아닙니다."}
		var v: PackedFloat64Array=Output.numbers(line)
		if v.size()!=22:return {"error":"관측기 출력 열이 부족합니다."}
		for value in v:
			if not is_finite(value):return {"error":"관측기 출력에 비유한 값이 있습니다."}
		var date: Dictionary={}
		for k in range(6):date[["year","month","day","hour","minute","second"][k]]=int(v[k])
		var time: float=Time.get_unix_time_from_datetime_dict(date)+v[6]*0.001
		if absf(time-start_utc-v[7])>0.02 or time<=previous or v[11]<=0 or v[18]<=0:return {"error":"관측기의 UTC·물리 시간 또는 품질이 유효하지 않습니다."}
		previous=time
		var rounding_square: float=0.0
		for token in tokens.slice(8,11):
			var parts: PackedStringArray=token.to_lower().split("e")
			var decimals: int=parts[0].get_slice(".",1).length()
			var exponent: int=int(parts[1]) if parts.size()==2 else 0
			rounding_square+=pow(0.5*pow(10.0,exponent-decimals)*6378000.0,2)
		var rounding: float=sqrt(rounding_square)
		if rounding>1000.0:return {"error":"이 사건의 관측기 위치 출력 정밀도가 충분하지 않습니다."}
		rows.append({"time_s":time,"position_m":[-v[8]*6378000.0,v[10]*6378000.0,v[9]*6378000.0],"position_rounding_bound_m":rounding,"b_t":[-v[15]*1e-9,v[17]*1e-9,v[16]*1e-9]})
	return {"error":"","schema":"solar-wind-native-observer/1","rows":rows}

static func sample(rows: Array,time: float) -> Dictionary:
	if rows.size()<2 or time<rows[0].time_s or time>rows[-1].time_s:return {}
	var left: int=0;var right: int=rows.size()-1
	while right-left>1:
		var middle: int=(left+right)/2
		if rows[middle].time_s<=time:left=middle
		else:right=middle
	var a: Dictionary=rows[left];var b: Dictionary=rows[right]
	if b.time_s-a.time_s>6.0:return {}
	var weight: float=(time-a.time_s)/(b.time_s-a.time_s)
	var p: Array=[];var field: Array=[]
	for k in range(3):
		p.append(lerpf(a.position_m[k],b.position_m[k],weight));field.append(lerpf(a.b_t[k],b.b_t[k],weight))
	return {"position_m":p,"b_t":field,"position_rounding_bound_m":lerpf(a.get("position_rounding_bound_m",0.0),b.get("position_rounding_bound_m",0.0),weight)}

static func same_position(value: Dictionary,position: Array) -> bool:
	if value.is_empty():return false
	var distance_square: float=0.0
	for axis in range(3):distance_square+=pow(value.position_m[axis]-position[axis],2)
	# Native E-format position print precision (~0.55 km at MMS), plus 10 m
	# for millisecond timestamp / trajectory interpolation. Compare in Float64.
	return sqrt(distance_square)<=value.get("position_rounding_bound_m",0.0)+10.0

static func window_mean(rows: Array,time: float) -> Dictionary:
	# Midpoint quadrature over the same 60-second window as the FGM vector mean.
	# Interpolate the official ~5-second samples; no best-fit lag is applied.
	var total: Array=[0.0,0.0,0.0]
	for i in range(60):
		var value: Dictionary=sample(rows,time-29.5+i)
		if value.is_empty():return {}
		for k in range(3):total[k]+=value.b_t[k]/60.0
	return {"bx":total[0],"by":total[1],"bz":total[2]}

static func compare(native: Dictionary,control: Dictionary,reference: Dictionary) -> Dictionary:
	if native.get("error","")!="" or control.get("error","")!="":return {"error":"완료된 두 공식 관측기 결과가 필요합니다."}
	for series in [native,control]:
		if not series.get("metadata") is Dictionary or not series.get("rows") is Array or series.rows.size()<2:return {"error":"공식 관측기 출처·시간열이 유효하지 않습니다."}
		var previous: float=-INF
		for row in series.rows:
			if not row is Dictionary or not Dataset.finite(row.get("time_s")) or row.time_s<=previous or not Dataset.vector_ok(row.get("position_m")) or not Dataset.vector_ok(row.get("b_t")):return {"error":"관측기 시간열의 순서·위치·자기장이 유효하지 않습니다."}
			if not Dataset.finite(row.get("position_rounding_bound_m",0.0)) or row.get("position_rounding_bound_m",0.0)<0 or row.get("position_rounding_bound_m",0.0)>1000:return {"error":"관측기 위치 출력의 반올림 정밀도가 유효하지 않습니다."}
			previous=row.time_s
	if reference.get("schema","")!="solar-wind-observations/1" or not reference.get("metadata") is Dictionary or not reference.get("rows") is Array or reference.rows.is_empty():return {"error":"독립 실제 관측 평균 자료가 필요합니다."}
	if reference.metadata.get("coordinate","")!=Dataset.COORDINATE or reference.metadata.get("units","")!="SI" or reference.metadata.get("time_basis","")!="UTC":return {"error":"실제 관측의 SI·UTC·좌표 기준이 다릅니다."}
	for m in [native.get("metadata",{}),control.get("metadata",{}),reference.get("metadata",{})]:
		if m.get("event_id","")!="2023-04-24" or not m.get("source_sha256") is String or m.source_sha256.length()!=64:return {"error":"동일 사건의 관측·모델 출처가 필요합니다."}
	if native.metadata.get("case_kind","")!="observed_event" or control.metadata.get("case_kind","")!="constant_control":return {"error":"실측 입력과 일정 입력 계산을 구분하세요."}
	if native.metadata.get("second_order_cfl")!=control.metadata.get("second_order_cfl"):return {"error":"서로 다른 수치 시간 간격의 결과는 이 대조 비교에 섞지 않습니다."}
	if not native.metadata.get("conditions_sha256") is String or native.metadata.conditions_sha256.length()!=64 or native.metadata.conditions_sha256!=control.metadata.get("conditions_sha256"):return {"error":"격자·시작·자기축·궤도·수치 설정이 다른 대조 계산을 섞을 수 없습니다."}
	var pairs: Array=[]
	for observation in reference.rows:
		if not observation is Dictionary or observation.get("valid")!=true or not Dataset.finite(observation.get("time_s")) or not Dataset.vector_ok(observation.get("position_m")) or not observation.get("observed") is Dictionary:return {"error":"실제 관측 표본의 시간·위치·품질이 유효하지 않습니다."}
		for component in ["bx","by","bz"]:
			if not Dataset.finite(observation.observed.get(component)):return {"error":"실제 관측 자기장 세 성분이 필요합니다."}
		var modeled: Dictionary=window_mean(native.rows,observation.time_s)
		var baseline: Dictionary=window_mean(control.rows,observation.time_s)
		if modeled.is_empty() or baseline.is_empty():return {"error":"모델의 60초 비교 구간에 관측기 출력 공백이 있습니다."}
		for series in [native,control]:
			var at: Dictionary=sample(series.rows,observation.time_s)
			if not same_position(at,observation.position_m):return {"error":"모델 관측기가 실제 MMS1 궤도에서 벗어났습니다."}
		var row: Dictionary=observation.duplicate(true)
		row["field_time_s"]=row.time_s;row["modeled"]=modeled;row["baseline"]=baseline
		pairs.append(row)
	var metadata: Dictionary={"event_id":"2023-04-24","title":"MMS1 · 실측 입력 MHD와 일정 입력 MHD","coordinate":Dataset.COORDINATE,"units":"SI","time_basis":"UTC","observation":reference.metadata,"model":native.metadata,"baseline":control.metadata,"baseline_definition":"Same BATS-R-US grid, start UTC, axis, orbit, conditioning and CFL 0.2; upstream n=5 cm^-3, T=100000 K, U=(-400,0,0) km/s, B=(0,0,-5) nT fixed. Different initial steady state follows each upstream input. Not the prescribed dipole model.","curve_labels":["MMS 관측","실측 입력 MHD","일정 입력 MHD"],"max_time_difference_s":0,"sampling_method":"FGM vector means [t-30,t+30). Official native AMR moving observer output ~5 s, linearly interpolated then 1 s midpoint quadrature over the same window. No display-grid extraction; no fitted lag or amplitude correction.","limitations":"짧은 8분 자기장 비교입니다. 13분 사전 조건화·거친 격자·전파 평면 근사가 남으며 격자·초기화 수렴은 검증하지 않았습니다. 총장은 평균 벡터의 크기입니다. FPI 밀도·속도 정확도나 지표 침적·위성 차폐 정확도를 뜻하지 않습니다. 기존 GAMERA 10:01–10:20과 다른 표본입니다."}
	metadata.limitations+=" 첫 09:40 중심 평균은 09:39:30–09:40:30이므로 사전 조건화 마지막 30초도 포함합니다."
	return {"error":"","data":{"schema":"solar-wind-match/1","metadata":metadata,"rows":pairs}}

static func from_folder(folder: String) -> Dictionary:
	var native: Dictionary=read_completed(folder)
	if not native.error.is_empty():return native
	return compare(native,IO.read_json(CONTROL),IO.read_json(REFERENCE))
