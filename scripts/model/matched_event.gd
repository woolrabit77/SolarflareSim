extends RefCounted
## Colocated, timestamp-preserving observation/model pairs, never a fitted time shift.
const Dataset=preload("res://scripts/model/research_dataset.gd")
const Config=preload("res://scripts/model/config.gd")
const Fields=preload("res://scripts/physics/fields.gd")
const EM=preload("res://scripts/physics/em.gd")
var metadata: Dictionary={}
var rows: Array=[]
var data: Dictionary={}
var error: String=""
const METRICS={"bx":[1e9,"nT"],"by":[1e9,"nT"],"bz":[1e9,"nT"],"b":[1e9,"nT"],"n_m3":[1e-6,"cm⁻³"],"speed":[1e-3,"km/s"]}

func load_path(path: String) -> String:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>33554432:return "비교 자료를 읽을 수 없거나 32 MiB를 초과했습니다."
	var candidate: Variant=JSON.parse_string(file.get_as_text())
	if not candidate is Dictionary:return "사건 비교 JSON이 아닙니다."
	return load_data(candidate)

func load_data(candidate: Dictionary) -> String:
	error=validate(candidate)
	if not error.is_empty():return error
	data=candidate.duplicate(true)
	metadata=data.metadata
	rows=data.rows
	if metadata.has("baseline"):return ""
	var config: Dictionary=Config.defaults()
	config.source_mode="Local boundary";config.satellite_enabled=false;config.shield_on=false
	var prescribed:=Fields.new(config)
	for r in rows:
		var b: PackedFloat64Array=prescribed.magnetic(PackedFloat64Array(r.position_m),r.time_s,false)
		r.baseline={"bx":b[0],"by":b[1],"bz":b[2]}
	return ""

static func validate(c: Dictionary) -> String:
	if c.get("schema","")!="solar-wind-match/1" or not c.get("metadata") is Dictionary:return "사건 비교 자료 규약이 아닙니다."
	var m: Dictionary=c.metadata
	if m.get("coordinate","")!=Dataset.COORDINATE or m.get("units","")!="SI" or m.get("time_basis","")!="UTC":return "비교는 같은 UTC·SI·GSM 변환 좌표가 필요합니다."
	for key in ["event_id","title","limitations","sampling_method"]:
		if not m.get(key) is String or m[key].is_empty():return "사건·출처·표본 추출 방법이 필요합니다."
	for source in ["observation","model"]:
		if not m.get(source) is Dictionary:return "관측과 모델 출처가 필요합니다."
		for key in ["source_url","source_sha256","hash_scope","event_id"]:
			if not m[source].get(key) is String or m[source][key].is_empty():return "관측·모델 출처 식별자가 필요합니다."
		if m[source].event_id!=m.event_id:return "서로 다른 사건의 관측과 MHD를 비교할 수 없습니다."
	if m.has("baseline"):
		if not m.baseline is Dictionary or m.baseline.get("event_id","")!=m.event_id or not m.baseline.get("source_sha256") is String or m.baseline.source_sha256.length()!=64 or not m.get("baseline_definition") is String:return "대조 모델의 출처·같은 사건·정의를 확인하세요."
	if m.has("curve_labels"):
		if not m.curve_labels is Array or m.curve_labels.size()!=3:return "그래프의 세 출처 이름이 필요합니다."
		for label in m.curve_labels:
			if not label is String:return "그래프 출처 이름은 문자열이어야 합니다."
	if not Dataset.finite(m.get("max_time_difference_s")) or m.max_time_difference_s<0 or m.max_time_difference_s>300:return "시각 허용 폭을 명시하세요."
	if not c.get("rows") is Array or c.rows.is_empty() or c.rows.size()>100000:return "비교 표본 수가 유효하지 않습니다."
	var previous: float=-INF
	for r in c.rows:
		if not r is Dictionary or not Dataset.finite(r.get("time_s")) or r.time_s<=previous or not Dataset.finite(r.get("field_time_s")):return "비교 시각이 유효하지 않습니다."
		previous=r.time_s
		if absf(r.time_s-r.field_time_s)>m.max_time_difference_s:return "허용 폭 밖의 시각을 짝지을 수 없습니다."
		if not Dataset.vector_ok(r.get("position_m")) or not r.get("valid") is bool:return "관측기 위치와 품질 표지가 필요합니다."
		for kind in (["observed","modeled","baseline"] if m.has("baseline") else ["observed","modeled"]):
			if not r.get(kind) is Dictionary:return "관측·모델 물리량이 필요합니다."
			for key in r[kind]:
				if not Dataset.finite(r[kind][key]):return "비유한 물리량은 유효 자료에 넣지 마세요."
	return ""

static func value(fields: Dictionary,key: String) -> Variant:
	if key in ["b","speed"]:
		var prefix: String="b" if key=="b" else "u"
		if not fields.has_all([prefix+"x",prefix+"y",prefix+"z"]):return null
		return sqrt(pow(fields[prefix+"x"],2)+pow(fields[prefix+"y"],2)+pow(fields[prefix+"z"],2))
	return fields.get(key)

func statistics(key: String,model: String="modeled") -> Dictionary:
	var errors: Array=[]
	for r in rows:
		if not r.valid:continue
		var observed: Variant=value(r.observed,key)
		var modeled: Variant=value(r[model],key)
		# Baseline and MHD metrics use the same valid paired population.
		if observed==null or modeled==null or value(r.modeled,key)==null:continue
		errors.append((modeled-observed)*METRICS[key][0])
	if errors.is_empty():return {"n":0,"unit":METRICS[key][1]}
	var sum_error: float=0;var sum_abs: float=0;var sum_square: float=0
	for e in errors:sum_error+=e;sum_abs+=absf(e);sum_square+=e*e
	return {"n":errors.size(),"bias":sum_error/errors.size(),"mae":sum_abs/errors.size(),"rmse":sqrt(sum_square/errors.size()),"unit":METRICS[key][1]}

func export_to(base: String) -> String:
	var stats: Dictionary={}
	for key in METRICS:
		stats[key]={"mhd":statistics(key)}
		stats[key]["baseline" if metadata.has("baseline") else "prescribed_baseline"]=statistics(key,"baseline")
	var json_file:=FileAccess.open(base+".json",FileAccess.WRITE)
	if json_file==null:return "사건 비교 JSON을 저장할 수 없습니다."
	json_file.store_string(JSON.stringify({"schema":"solar-wind-match-results/1","metadata":metadata,"statistics":stats,"rows":rows,"baseline_definition":metadata.get("baseline_definition","App defaults: centered Earth 30 microtesla, fixed in-plane dipole 79 degrees, constant IMF 5 nT at 45 degrees, satellite disabled; same 3D positions; not event-matched forcing.")},"\t"))
	json_file.close()
	var csv:=FileAccess.open(base+".csv",FileAccess.WRITE)
	if csv==null:return "사건 비교 CSV를 저장할 수 없습니다."
	csv.store_csv_line(PackedStringArray(["utc_s","saved_field_utc_s","valid","x_m","y_m","z_m","observed_bx_t","observed_by_t","observed_bz_t","mhd_bx_t","mhd_by_t","mhd_bz_t","baseline_bx_t","baseline_by_t","baseline_bz_t"]))
	for r in rows:
		var columns:=PackedStringArray([str(r.time_s),str(r.field_time_s),str(r.valid)])
		for p in r.position_m:columns.append(str(p))
		for source in ["observed","modeled","baseline"]:
			for component in ["bx","by","bz"]:columns.append(str(r[source][component]) if r[source].has(component) else "")
		csv.store_csv_line(columns)
	return ""
