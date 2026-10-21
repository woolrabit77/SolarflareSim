extends RefCounted
## Immutable SI data with explicit quality and physical time. No solver state.
const COORDINATE="LOCAL_SUN_MINUS_X_NORTH_PLUS_Y"
const FIELDS=["n_m3","p_pa","ux","uy","uz","bx","by","bz","jx","jy","jz"]
var data: Dictionary={}
var kind: String=""
var metadata: Dictionary={}
var axes: Array=[]
var shape:=Vector3i.ZERO
var times:=PackedFloat64Array()
var rows: Array=[]
var frames: Array=[]
var error: String=""

func load_path(path: String) -> String:
	if not FileAccess.file_exists(path):return "자료 파일을 찾을 수 없습니다."
	if FileAccess.get_file_as_bytes(path).size()>134217728:return "재생 자료는 128 MiB 이하로 변환하세요."
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:return "재생 JSON 형식이 아닙니다."
	return load_data(parsed)

static func finite(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func vector_ok(value: Variant) -> bool:
	return value is Array and value.size()==3 and finite(value[0]) and finite(value[1]) and finite(value[2])

static func metric(s: Dictionary,field: String) -> float:
	return metric_si(s,field)*{"speed":1e-3,"b":1e9,"j":1e6,"n_m3":1e-6,"p_pa":1e9}[field]

static func metric_si(s: Dictionary,field: String) -> float:
	if field in ["speed","b","j"]:
		var prefix: String={"speed":"u","b":"b","j":"j"}[field]
		return sqrt(s[prefix+"x"]*s[prefix+"x"]+s[prefix+"y"]*s[prefix+"y"]+s[prefix+"z"]*s[prefix+"z"])
	return s[field]

func load_data(candidate: Dictionary) -> String:
	error=validate(candidate)
	if not error.is_empty():return error
	data=candidate.duplicate(true)
	kind=data.kind
	metadata=data.metadata
	times=PackedFloat64Array()
	rows=[]
	frames=[]
	axes=[]
	if kind=="observations":
		rows=data.rows
		for item in rows:times.append(item.utc_s)
	else:
		for a in data.axes_m:axes.append(PackedFloat64Array(a))
		shape=Vector3i(axes[0].size(),axes[1].size(),axes[2].size())
		for f in data.frames:
			var fields: Dictionary={}
			for key in FIELDS:fields[key]=PackedFloat64Array(f.fields[key])
			frames.append({"valid":f.valid,"fields":fields})
			times.append(f.time_s)
	return ""

static func validate(c: Dictionary) -> String:
	if c.get("schema","")!="solar-wind-research/1" or not c.get("kind","") in ["observations","mhd"]:return "알 수 없는 재생 자료 규약입니다."
	if not c.get("metadata") is Dictionary:return "출처와 단위 정보가 필요합니다."
	var m: Dictionary=c.metadata
	for key in ["title","source_url","source_sha256","source_revision","coordinate","units","time_basis","limitations"]:
		if not m.get(key) is String or m[key].is_empty():return "필수 출처 정보 누락: "+key
	if m.coordinate!=COORDINATE or m.units!="SI":return "SI 단위와 지정된 오른손 좌표로 변환하세요."
	if m.source_sha256.length()!=64 or not m.source_sha256.is_valid_hex_number():return "원본 SHA256이 필요합니다."
	var previous: float=-INF
	if c.kind=="observations":
		if m.time_basis!="bow_shock_nose_UTC" or not finite(m.get("extra_delay_s")) or m.extra_delay_s!=0:return "OMNI의 중복 시간 이동을 허용하지 않습니다."
		if not finite(m.get("cadence_s")) or m.cadence_s<=0:return "자료 간격이 필요합니다."
		if not c.get("rows") is Array or c.rows.is_empty() or c.rows.size()>100000:return "관측 표본 수가 유효하지 않습니다."
		for r in c.rows:
			if not r is Dictionary or not finite(r.get("utc_s")) or r.utc_s<=previous or not r.get("valid") is bool:return "관측 시각·품질이 유효하지 않습니다."
			previous=r.utc_s
			if r.valid:
				for key in ["n_m3","speed_m_s","temperature_k"]:
					if not finite(r.get(key)) or r[key]<=0:return "유효 관측값은 양의 SI 수치여야 합니다."
				if not vector_ok(r.get("b_t")):return "IMF 벡터가 필요합니다."
	else:
		if not m.time_basis in ["steady_state","UTC","simulation_seconds"] or not finite(m.get("radius_m")) or m.radius_m<=0:return "MHD 시각·길이 기준이 필요합니다."
		if m.has("inner_boundary_rp") and (not finite(m.inner_boundary_rp) or m.inner_boundary_rp<0):return "내부 경계는 유한한 음이 아닌 반지름이어야 합니다."
		if not c.get("axes_m") is Array or c.axes_m.size()!=3:return "3차원 격자가 필요합니다."
		var count: int=1
		for axis in c.axes_m:
			if not axis is Array or axis.size()<2:return "각 격자 축에 두 점 이상이 필요합니다."
			previous=-INF
			for x in axis:
				if not finite(x) or x<=previous:return "격자 축은 증가하는 유한 수치여야 합니다."
				previous=x
			count*=axis.size()
		if count>1000000:return "표시 격자는 백만 점 이하로 변환하세요."
		if not c.get("frames") is Array or c.frames.is_empty() or c.frames.size()*count>4000000:return "MHD 재생 크기가 유효하지 않습니다."
		if m.time_basis=="steady_state" and c.frames.size()!=1:return "정상상태 사례를 시간 진화로 표시할 수 없습니다."
		previous=-INF
		for f in c.frames:
			if not f is Dictionary or not finite(f.get("time_s")) or f.time_s<=previous:return "물리 시각은 중복 없이 증가해야 합니다."
			previous=f.time_s
			if not f.get("valid") is Array or f.valid.size()!=count or not f.get("fields") is Dictionary:return "격자 품질/장 배열이 맞지 않습니다."
			for valid in f.valid:
				if not valid is bool:return "격자 품질 mask는 참/거짓이어야 합니다."
			for key in FIELDS:
				if not f.fields.get(key) is Array or f.fields[key].size()!=count:return "MHD 장 누락 또는 크기 오류: "+key
				for i in range(count):
					var v: Variant=f.fields[key][i]
					if not finite(v) or (f.valid[i] and key in ["n_m3","p_pa"] and v<0):return "MHD 장 값이 유효하지 않습니다."
	return ""

func index_at(time: float) -> int:
	if times.is_empty() or time<times[0] or time>times[-1]:return -1
	return clampi(times.bsearch(time,false)-1,0,times.size()-1)

func observation_at(time: float) -> Dictionary:
	var index: int=index_at(time)
	if index<0:return {}
	var r: Dictionary=rows[index]
	if not r.valid or time-r.utc_s>=float(metadata.cadence_s):return {}
	return r

func sample(position: PackedFloat64Array, time: float) -> Dictionary:
	return sample_fields(position,time,FIELDS)

func sample_fields(position: PackedFloat64Array, time: float, keys: Array) -> Dictionary:
	var frame_index: int=index_at(time)
	if kind!="mhd" or frame_index<0 or position.size()!=3:return {}
	var ijk:=Vector3i.ZERO
	var fractions:=PackedFloat64Array()
	for a in range(3):
		if position[a]<axes[a][0] or position[a]>axes[a][-1]:return {}
		var i: int=clampi(axes[a].bsearch(position[a])-1,0,axes[a].size()-2)
		ijk[a]=i
		fractions.append((position[a]-axes[a][i])/(axes[a][i+1]-axes[a][i]))
	var f: Dictionary=frames[frame_index]
	var result: Dictionary={}
	for key in keys:result[key]=0.0
	for dz in range(2):
		for dy in range(2):
			for dx in range(2):
				var weight: float=(fractions[0] if dx else 1.0-fractions[0])*(fractions[1] if dy else 1.0-fractions[1])*(fractions[2] if dz else 1.0-fractions[2])
				if weight<1e-14:continue
				var id: int=((ijk.z+dz)*shape.y+ijk.y+dy)*shape.x+ijk.x+dx
				if not f.valid[id]:return {}
				for key in keys:result[key]+=f.fields[key][id]*weight
	return result

func vector_at(p: Vector3, time: float, prefix: String) -> Vector3:
	var s: Dictionary=sample_fields(PackedFloat64Array([p.x,p.y,p.z]),time,[prefix+"x",prefix+"y",prefix+"z"])
	if s.is_empty():return Vector3.ZERO
	return Vector3(s[prefix+"x"],s[prefix+"y"],s[prefix+"z"])

func streamline(seed: Vector3,time: float,prefix: String,step_m: float,max_steps: int=240,direction: float=1.0) -> PackedVector3Array:
	# Integrate in all three dimensions; Vector3 is a display-only trace.
	var points:=PackedVector3Array()
	var p: Vector3=seed
	for i in range(max_steps):
		var v: Vector3=vector_at(p,time,prefix)
		if v.length()<1e-25:break
		points.append(p)
		var mid: Vector3=p+v.normalized()*step_m*0.5*direction
		var vm: Vector3=vector_at(mid,time,prefix)
		if vm.length()<1e-25:break
		p+=vm.normalized()*step_m*direction
	return points

func pathline(seed: Vector3, start_s: float, end_s: float, max_step_m: float, max_steps: int=256) -> PackedVector3Array:
	var points:=PackedVector3Array()
	if metadata.time_basis=="steady_state" or end_s<=start_s:return points
	var t: float=start_s
	var p: Vector3=seed
	points.append(p)
	for i in range(max_steps):
		if t>=end_s-1e-8:break
		var v: Vector3=vector_at(p,t,"u")
		if v.length()<1e-8:break
		var frame: int=index_at(t)
		var next_s: float=times[frame+1] if frame>=0 and frame+1<times.size() else end_s
		var dt: float=minf(end_s-t,minf(max_step_m/v.length(),next_s-t))
		if dt<=1e-9:break
		var mid: Vector3=p+v*dt*0.5
		var vm: Vector3=vector_at(mid,t+dt*0.5,"u")
		if vm.length()<1e-8:break
		var next: Vector3=p+vm*dt
		if sample_fields(PackedFloat64Array([next.x,next.y,next.z]),t+dt,["ux"]).is_empty():break
		p=next;t+=dt;points.append(p)
	return points
