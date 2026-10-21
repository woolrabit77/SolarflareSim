extends RefCounted
## Official PostIDL uniform-volume bins. The printed coordinates are averaged
## source-cell centers; grid axes must come from the header, not those columns.
const Dataset=preload("res://scripts/model/research_dataset.gd")
const REVISION="18794b493c1a39654fe7c7c7a068b5340b17be0a"
var result: Dictionary={}

static func numbers(line: String) -> PackedFloat64Array:
	return line.replace("\t"," ").strip_edges().split_floats(" ",false)

static func section(lines: PackedStringArray,key: String,count: int) -> Array:
	var start: int=Array(lines).find(key)
	var values: Array=[]
	if start<0:return values
	for i in range(count):
		if start+1+i>=lines.size():return []
		values.append(lines[start+1+i].strip_edges())
	return values

static func read_frame(path: String) -> Dictionary:
	var header_path: String=path.get_basename()+".h"
	var header: PackedStringArray=FileAccess.get_file_as_string(header_path).replace("\r","").split("\n")
	var bounds: Array=section(header,"#PLOTRANGE",6)
	var spacing: Array=section(header,"#PLOTRESOLUTION",3)
	if bounds.size()!=6 or spacing.size()!=3:return {"error":"MHD 원 헤더의 영역·간격이 없습니다."}
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>67108864:return {"error":"MHD 출력이 없거나 프레임이 64 MiB를 초과했습니다."}
	var units: String=file.get_line()
	var state: PackedFloat64Array=numbers(file.get_line())
	var dims: PackedFloat64Array=numbers(file.get_line())
	var parameters: PackedFloat64Array=numbers(file.get_line())
	var names: PackedStringArray=file.get_line().strip_edges().split(" ",false)
	if state.size()!=5 or dims.size()!=3 or parameters.size()<2 or int(state[2])!=3 or int(state[4])!=11 or names.slice(0,14)!=PackedStringArray(["x","y","z","Rho","Ux","Uy","Uz","Bx","By","Bz","P","jx","jy","jz"]):return {"error":"고정 버전 3D MHD PostIDL 형식과 다릅니다."}
	if not units.contains("Mp/cc km/s km/s km/s nT nT nT nPa uA/m2 uA/m2 uA/m2"):return {"error":"MHD 차원 단위를 확인할 수 없습니다."}
	var nx: int=int(dims[0]);var ny: int=int(dims[1]);var nz: int=int(dims[2])
	var count: int=nx*ny*nz
	if nx<2 or ny<2 or nz<2 or count>1000000:return {"error":"MHD 출력 격자 크기가 유효하지 않습니다."}
	var radius: float=parameters[0]
	var gsm_axes: Array=[]
	for a in range(3):
		var axis: Array=[]
		var minimum: float=numbers(bounds[2*a])[0]
		var dx: float=numbers(spacing[a])[0]
		if not is_finite(dx) or dx<=0:return {"error":"MHD 출력 간격이 유효하지 않습니다."}
		for i in range(int(dims[a])):axis.append((minimum+(i+0.5)*dx)*radius)
		gsm_axes.append(axis)
	var axes: Array=[[],gsm_axes[2],gsm_axes[1]]
	for i in range(nx):axes[0].append(-gsm_axes[0][nx-1-i])
	var fields: Dictionary={};var valid: Array=[]
	valid.resize(count);valid.fill(false)
	for key in Dataset.FIELDS:
		fields[key]=[];fields[key].resize(count);fields[key].fill(0.0)
	for index in range(count):
		var v: PackedFloat64Array=numbers(file.get_line())
		if v.size()!=14:return {"error":"MHD 출력 행 수 또는 열 수가 맞지 않습니다."}
		for value in v:
			if not is_finite(value):return {"error":"MHD 출력에 비유한 값이 있습니다."}
		var gx: int=index%nx;var gy: int=(index/nx)%ny;var gz: int=index/(nx*ny)
		var target: int=(gy*nz+gz)*nx+(nx-1-gx)
		valid[target]=sqrt(pow(axes[0][nx-1-gx],2)+pow(axes[1][gz],2)+pow(axes[2][gy],2))>parameters[1]*radius and v[3]>=0 and v[10]>=0
		var ordered: Array=[v[3]*1e6,v[10]*1e-9,-v[4]*1e3,v[6]*1e3,v[5]*1e3,-v[7]*1e-9,v[9]*1e-9,v[8]*1e-9,-v[11]*1e-6,v[13]*1e-6,v[12]*1e-6]
		for k in range(Dataset.FIELDS.size()):fields[Dataset.FIELDS[k]][target]=ordered[k]
	return {"axes":axes,"radius":radius,"inner":parameters[1],"frame":{"time_s":state[1],"valid":valid,"fields":fields},"error":""}

func convert(folder: String) -> void:
	result=load_folder(folder)
	if not result.error.is_empty():return
	var dataset:=Dataset.new()
	var issue: String=dataset.load_data(result.data)
	if not issue.is_empty():result={"error":issue};return
	var file_path: String=folder.path_join("research.json")
	var output:=FileAccess.open(file_path,FileAccess.WRITE)
	if output==null:result={"error":"계산 출력은 있지만 변환 JSON을 저장할 수 없습니다: "+file_path};return
	output.store_string(JSON.stringify(result.data))
	output.flush()
	var saved: bool=output.get_error()==OK
	output.close()
	if not saved:result={"error":"계산 출력 JSON을 쓰는 중 오류가 발생했습니다: "+file_path};return
	result={"error":"","dataset":dataset,"path":file_path}

static func load_folder(folder: String) -> Dictionary:
	var event_info: Dictionary={}
	if FileAccess.file_exists(folder.path_join("event-job.json")):
		var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("event-job.json")))
		if not parsed is Dictionary or parsed.get("schema","")!="solar-wind-mhd-job/1" or not parsed.get("input_sha256") is Dictionary:return {"error":"사건 계산의 원 입력 기록이 올바르지 않습니다."}
		for key in ["start_utc_s","evaluation_start_utc_s","end_utc_s"]:
			if not Dataset.finite(parsed.get(key)):return {"error":"사건 계산 UTC 기준이 유효하지 않습니다."}
		for key in ["title","event_id","case_kind","limitations"]:
			if not parsed.get(key) is String or parsed[key].is_empty():return {"error":"사건 계산의 제목·사건·조건을 확인할 수 없습니다."}
		if not parsed.get("driver_metadata") is Dictionary or not parsed.driver_metadata.get("limitations") is String:return {"error":"사건 경계 입력의 출처 기록이 없습니다."}
		for name in ["PARAM.in","IMF.dat","MMS1.dat"]:
			var expected: Variant=parsed.input_sha256.get(name)
			if not expected is String or expected.length()!=64 or FileAccess.get_sha256(folder.path_join(name))!=expected:return {"error":"실제 계산 입력 해시 불일치: "+name}
		if not parsed.start_utc_s<parsed.evaluation_start_utc_s or not parsed.evaluation_start_utc_s<parsed.end_utc_s:return {"error":"사건 계산 시각 순서가 올바르지 않습니다."}
		var start_values: Array=section(FileAccess.get_file_as_string(folder.path_join("PARAM.in")).replace("\r","").split("\n"),"#STARTTIME",6)
		if start_values.size()!=6:return {"error":"원 입력의 실제 시작 시각이 없습니다."}
		var start: Dictionary={}
		for i in range(6):start[["year","month","day","hour","minute","second"][i]]=int(start_values[i].split("\t")[0])
		if Time.get_unix_time_from_datetime_dict(start)!=int(parsed.start_utc_s):return {"error":"기록의 UTC와 원 해석기 시작 시각이 다릅니다."}
		event_info=parsed
	var directory: String=folder.path_join("GM/IO2")
	var names:=DirAccess.get_files_at(directory)
	names.sort()
	var frames: Array=[];var axes: Array=[];var radius: float=0;var inner: float=0
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256)
	var paths: Array=[];var previous: float=-INF
	for name in names:
		if not name.ends_with(".out") or not name.contains("_t"):continue
		var path: String=directory.path_join(name)
		var parsed: Dictionary=read_frame(path)
		if not parsed.error.is_empty():return parsed
		if parsed.frame.time_s<=previous:return {"error":"실제 MHD 시각이 증가하지 않습니다."}
		if frames.is_empty():axes=parsed.axes;radius=parsed.radius;inner=parsed.inner
		elif axes!=parsed.axes or not is_equal_approx(radius,parsed.radius):return {"error":"출력 프레임의 표시 격자가 달라졌습니다."}
		previous=parsed.frame.time_s
		if not event_info.is_empty():
			if parsed.frame.time_s+event_info.start_utc_s<event_info.evaluation_start_utc_s:continue
			parsed.frame["elapsed_s"]=parsed.frame.time_s
			parsed.frame.time_s+=event_info.start_utc_s
		frames.append(parsed.frame)
		hash.update(FileAccess.get_file_as_bytes(path));paths.append(name)
	if frames.is_empty():return {"error":"완료된 시간 의존 MHD 출력이 없습니다."}
	var metadata: Dictionary={"body_name":"Earth","title":"직접 계산 · 지구 동압 증가 실험","source_url":"https://github.com/SWMFsoftware/BATSRUS/tree/"+REVISION,"source_sha256":hash.finish().hex_encode(),"hash_scope":"Concatenated completed PostIDL .out bytes in source_files order; not the upstream source archive","source_revision":REVISION,"coordinate":Dataset.COORDINATE,"units":"SI","time_basis":"simulation_seconds","radius_m":radius,"inner_boundary_rp":inner,"source_files":paths,"source_job":folder,"limitations":"탐색용 거친 3D 이상 MHD (124,000셀, 최소 0.8 RE). 초기 정상 반복 1,200회는 물리 시간에 포함하지 않습니다. t=180 s에 상류 양성자 환산 밀도 5→20 cm⁻³, 속도 400 km/s 고정, 종료 1,200 s. 공개 GAMERA·MMS 사건과 다른 통제 실험이며 관측 정확도 검증이 아닙니다. 내부 2.5 RE 제외, 전리권 완전 결합·국소 인공장 차폐 없음. CPU 다중 코어 계산, Rusanov 2차 minmod, CFL 0.6, B0+B1 진화, 기본 divB 소스 처리, Boris c=0.02c. 화면은 공식 PostIDL의 체적 평균/1차 복제 격자이며 원 AMR 격자와 구별합니다.","display_sampling":"Uniform bins from original header PLOTRANGE/PLOTRESOLUTION. Official PostIDL volume restriction and constant prolongation; printed source-center coordinates are not relabeled as a uniform mesh.","parameters_sha256":FileAccess.get_sha256(folder.path_join("PARAM.in"))}
	if not event_info.is_empty():
		metadata.title=event_info.title;metadata.time_basis="UTC";metadata.event_id=event_info.event_id
		metadata["event_driver"]=event_info.driver_metadata;metadata["case_kind"]=event_info.case_kind
		metadata["simulation_start_utc_s"]=event_info.start_utc_s;metadata["evaluation_start_utc_s"]=event_info.evaluation_start_utc_s
		metadata.limitations=event_info.limitations+"\n"+event_info.driver_metadata.limitations
		metadata["observer_track_path"]=folder.path_join("observer-track.json")
	return {"error":"","data":{"schema":"solar-wind-research/1","kind":"mhd","metadata":metadata,"axes_m":axes,"frames":frames}}
