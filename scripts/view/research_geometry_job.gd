extends RefCounted
const Palette=preload("res://scripts/model/result_palette.gd")
const Dataset=preload("res://scripts/model/research_dataset.gd")
## Worker owns geometry buffers and never touches the live scene.
var field: String="n_m3"
var plane: int=2
var offset_r: float=0.0
var density: int=24
var show_magnetic: bool=true
var show_velocity: bool=true
var show_map: bool=true
var show_paths: bool=false
var logarithmic: bool=false
var automatic_range: bool=true
var low: float=0.1
var high: float=30.0
var field_low: float=0.0
var field_high: float=1.0
var slice_bounds:=Rect2()
var velocity_lines: Array=[]
var magnetic_lines: Array=[]
var path_lines: Array=[]
var line_values: Dictionary={}
var sampling_ms: float=0.0
var result: Dictionary={}

func run(d: RefCounted,time: float,options: Dictionary) -> void:
	for key in options:set(key,options[key])
	var started: int=Time.get_ticks_usec()
	velocity_lines=[]
	magnetic_lines=[]
	path_lines=[];line_values={"velocity":[],"magnetic":[],"paths":[]}
	var r: float=d.metadata.radius_m
	var indices: Array=[[1,2],[0,2],[0,1]][plane]
	var a: PackedFloat64Array=d.axes[indices[0]]
	var b: PackedFloat64Array=d.axes[indices[1]]
	var fixed: float=offset_r*r
	if fixed<d.axes[plane][0] or fixed>d.axes[plane][-1]:
		result={"image":Image.create(1,1,false,Image.FORMAT_RGBA8),"bounds":Rect2(),"velocity":[],"magnetic":[],"low":0.0,"high":1.0,"elapsed_ms":0.0,"message":"선택한 단면은 자료 범위 밖입니다. 위치를 바꾸세요.","field_time":time}
		return
	slice_bounds=Rect2(a[0]/r,b[0]/r,(a[-1]-a[0])/r,(b[-1]-b[0])/r)
	var keys: Array=metric_keys()
	var img:=Image.create(1,1,false,Image.FORMAT_RGBA8)
	field_low=low;field_high=high
	if show_map or automatic_range:
		var values:=PackedFloat64Array()
		var valid:=PackedByteArray()
		field_low=INF
		field_high=-INF
		for y in range(b.size()):
			for x in range(a.size()):
				var p:=PackedFloat64Array([0.0,0.0,0.0])
				p[indices[0]]=lerpf(a[0],a[-1],float(x)/float(a.size()-1));p[indices[1]]=lerpf(b[0],b[-1],float(y)/float(b.size()-1));p[plane]=fixed
				var s: Dictionary=d.sample_fields(p,time,keys)
				var v: float=Dataset.metric_si(s,field) if not s.is_empty() else 0.0
				values.append(v)
				valid.append(int(not s.is_empty()))
				if not s.is_empty():field_low=minf(field_low,v);field_high=maxf(field_high,v)
		if not automatic_range:field_low=low;field_high=maxf(high,low+1e-20)
		if not is_finite(field_low):field_low=0.0;field_high=1.0
		img=Image.create(a.size(),b.size(),false,Image.FORMAT_RGBA8)
		for y in range(b.size()):
			for x in range(a.size()):
				var id: int=y*a.size()+x
				img.set_pixel(x,b.size()-1-y,Palette.color(values[id],field_low,field_high,logarithmic) if valid[id] else Color(0.02,0.03,0.05,1))
	# Stable seed identities at all output times. More seeds change display only.
	for i in range(density):
		var seed:=Vector3.ZERO
		seed[indices[0]]=a[0]+0.6*r
		seed[indices[1]]=lerpf(b[0]+0.6*r,b[-1]-0.6*r,float(i+1)/float(density+1))
		seed[plane]=fixed
		if show_velocity:velocity_lines.append(d.streamline(seed,time,"u",r*0.4,240))
		if show_paths and d.metadata.time_basis!="steady_state":path_lines.append(d.pathline(seed,maxf(d.times[0],time-600.0),time,r*0.4,256))
	if show_magnetic:
		for i in range(density):
			var seed:=Vector3.ZERO
			var angle: float=TAU*float(i)/float(density)
			seed[indices[0]]=cos(angle)*4.0*r
			seed[indices[1]]=sin(angle)*4.0*r
			seed[plane]=fixed
			for direction in [-1.0,1.0]:magnetic_lines.append(d.streamline(seed,time,"b",r*0.2,240,direction))
	for pair in [["velocity",velocity_lines],["magnetic",magnetic_lines],["paths",path_lines]]:
		for path in pair[1]:
			var values_for_line:=PackedFloat64Array()
			for p in path:
				var sample: Dictionary=d.sample_fields(PackedFloat64Array([p.x,p.y,p.z]),time,keys)
				values_for_line.append(Dataset.metric_si(sample,field) if not sample.is_empty() else NAN)
			line_values[pair[0]].append(values_for_line)
	sampling_ms=float(Time.get_ticks_usec()-started)/1000.0

	result={"image":img,"bounds":slice_bounds,"velocity":velocity_lines,"magnetic":magnetic_lines,"paths":path_lines,"line_values":line_values,"low":field_low,"high":field_high,"elapsed_ms":sampling_ms,"message":"","field_time":time}

func metric_keys() -> Array:
	return {"b":["bx","by","bz"],"n_m3":["n_m3"],"speed":["ux","uy","uz"],"p_pa":["p_pa"],"j":["jx","jy","jz"]}[field]
