extends RefCounted
const Dataset=preload("res://scripts/model/research_dataset.gd")
var dataset: RefCounted
var running: bool=false
var time: float=0.0
var rate: float=100.0
var revision: int=0
var probe:=PackedFloat64Array([-6.0*6.371e6,0.0,0.0])
var track: Array=[]
var track_times:=PackedFloat64Array()
var probe_label: String="가상 관측기"

func open(path: String) -> String:
	var candidate:=Dataset.new()
	var error: String=candidate.load_path(path)
	if not error.is_empty():return error
	dataset=candidate
	time=dataset.times[0]
	running=false
	track=[]
	probe_label="가상 관측기"
	revision+=1
	return ""

func tick(delta: float) -> void:
	if not running or dataset==null:return
	time=minf(time+maxf(delta,0.0)*rate,end_time())
	if time>=end_time():running=false

func seek(value: float) -> void:
	if dataset!=null:time=clampf(value,start_time(),end_time())

func play() -> void:
	if dataset==null or end_time()<=start_time():return
	if time>=end_time():time=start_time()
	running=true

func field_time(t: float) -> float:
	if dataset.kind!="mhd":return t
	if dataset.metadata.time_basis=="steady_state":return dataset.times[0]
	var index: int=dataset.index_at(t)
	return dataset.times[index] if index>=0 else t

func start_time() -> float:
	return track[0].time_s if not track.is_empty() and dataset.metadata.time_basis=="steady_state" else dataset.times[0]

func end_time() -> float:
	return track[-1].time_s if not track.is_empty() and dataset.metadata.time_basis=="steady_state" else dataset.times[-1]

func position_at(t: float) -> PackedFloat64Array:
	if track.is_empty():return probe
	if t<track[0].time_s or t>track[-1].time_s:return PackedFloat64Array()
	if track.size()==1:return PackedFloat64Array(track[0].position_m)
	var i: int=clampi(track_times.bsearch(t)-1,0,track.size()-2)
	var fraction: float=(t-track[i].time_s)/(track[i+1].time_s-track[i].time_s)
	var result:=PackedFloat64Array()
	for a in range(3):result.append(lerpf(track[i].position_m[a],track[i+1].position_m[a],fraction))
	return result

func load_track(path: String) -> String:
	if dataset==null or dataset.kind!="mhd":return "MHD 자료를 먼저 여세요."
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or parsed.get("coordinate","")!=Dataset.COORDINATE or parsed.get("units","")!="SI" or parsed.get("time_basis","")!=dataset.metadata.time_basis:return "궤도의 좌표·SI 단위·시간 기준이 MHD 자료와 같아야 합니다."
	if not parsed.get("rows") is Array or parsed.rows.is_empty() or parsed.rows.size()>100000:return "궤도 표본 수가 유효하지 않습니다."
	var previous: float=-INF
	for r in parsed.rows:
		if not r is Dictionary or not Dataset.finite(r.get("time_s")) or r.time_s<=previous or not Dataset.vector_ok(r.get("position_m")):return "궤도 시각과 3D 위치를 확인하세요."
		previous=r.time_s
	track=parsed.rows.duplicate(true)
	probe_label=str(parsed.get("title","가상 관측 궤도"))
	track_times=PackedFloat64Array()
	for row in track:track_times.append(row.time_s)
	running=false
	time=start_time()
	revision+=1
	return ""

func probe_rows() -> Array:
	var result: Array=[]
	if dataset==null or dataset.kind!="mhd":return result
	var sample_times: Array=Array(dataset.times)
	if not track.is_empty() and dataset.metadata.time_basis=="steady_state":
		sample_times=[]
		for i in range(257):sample_times.append(lerpf(start_time(),end_time(),float(i)/256.0))
	for t in sample_times:
		var p: PackedFloat64Array=position_at(t)
		var fields: Dictionary=dataset.sample(p,field_time(t))
		result.append({"observer_time_s":t,"field_time_s":field_time(t),"position_m":Array(p),"valid":not fields.is_empty(),"fields":fields})
	return result

func export_probe(base: String) -> String:
	if dataset==null or dataset.kind!="mhd":return "MHD 가상 관측 자료가 없습니다."
	var rows: Array=probe_rows()
	var f:=FileAccess.open(base+".csv",FileAccess.WRITE)
	if f==null:return "CSV 파일을 저장할 수 없습니다."
	var header:=PackedStringArray(["observer_time_s","physical_field_time_s","x_m","y_m","z_m","valid"])
	header.append_array(Dataset.FIELDS)
	f.store_csv_line(header)
	for r in rows:
		var columns:=PackedStringArray([str(r.observer_time_s),str(r.field_time_s)])
		for a in range(3):columns.append(str(r.position_m[a]) if r.position_m.size()==3 else "")
		columns.append(str(r.valid))
		for key in Dataset.FIELDS:columns.append(str(r.fields[key]) if r.valid and not key in dataset.metadata.get("derived_fields",[]) else "")
		f.store_csv_line(columns)
	f.close()
	var meta:=FileAccess.open(base+".json",FileAccess.WRITE)
	if meta==null:return "출처 JSON을 저장할 수 없습니다."
	for r in rows:
		for key in dataset.metadata.get("derived_fields",[]):r.fields.erase(key)
	meta.store_string(JSON.stringify({"metadata":dataset.metadata,"excluded_fields":dataset.metadata.get("derived_fields",[]),"probe_definition":"fixed 3D point" if track.is_empty() else "piecewise-linear supplied 3D trajectory; no extrapolation","fixed_position_m":Array(probe),"track":track,"rows":rows},"\t"))
	return ""
