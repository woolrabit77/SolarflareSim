extends Control
const Dataset=preload("res://scripts/model/research_dataset.gd")
const Lang=preload("res://scripts/ui/language.gd")
const Num=preload("res://scripts/model/number_format.gd")
var player: RefCounted
var viewer: Control
var signature: String=""
var samples: Array=[]
var font: Font

func _ready() -> void:
	custom_minimum_size=Vector2(390,170)
	font=Lang.font()

func refresh() -> void:
	if player.dataset==null or player.dataset.kind!="mhd":
		samples=[]
		signature=""
		queue_redraw()
		return
	var key: String=str(player.revision)+str(player.probe)+viewer.field
	if signature!=key:
		signature=key
		samples=player.probe_rows()
	queue_redraw()

func _draw() -> void:
	if font==null:return
	draw_rect(Rect2(Vector2.ZERO,size),Color("07121e"))
	if samples.is_empty():
		draw_string(font,Vector2(12,28),"MHD 자료를 열면 가상 관측 그래프를 표시합니다.",HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("9eb8c9"))
		return
	var area:=Rect2(45,35,size.x-65,size.y-65)
	draw_rect(area,Color("365064"),false)
	var values: Array=[]
	var low: float=INF
	var high: float=-INF
	for row in samples:
		var v: Variant=Dataset.metric(row.fields,viewer.field) if row.valid else null
		values.append(v)
		if v!=null:low=minf(low,v);high=maxf(high,v)
	var color:=Color("77e4cb")
	draw_string(font,Vector2(12,20),viewer.metric_label()+" · 가상 관측",HORIZONTAL_ALIGNMENT_LEFT,-1,12,color)
	if not is_finite(low):
		draw_string(font,Vector2(55,75),"관측 경로에 유효 자료가 없습니다.",HORIZONTAL_ALIGNMENT_LEFT,-1,12,color)
		return
	if high-low<1e-20:high=low+maxf(absf(low)*0.1,1e-12)
	var previous:=Vector2.ZERO
	var okay: bool=false
	var first: float=samples[0].observer_time_s
	var last: float=samples[-1].observer_time_s
	for i in range(samples.size()):
		if values[i]==null:okay=false;continue
		var point:=Vector2(area.position.x+area.size.x*(samples[i].observer_time_s-first)/maxf(last-first,1),area.end.y-area.size.y*(values[i]-low)/(high-low))
		if okay:draw_line(previous,point,color,1.5,true)
		else:draw_circle(point,2.5,color)
		previous=point;okay=true
	draw_string(font,Vector2(3,area.position.y+10),Num.number(high,3),HORIZONTAL_ALIGNMENT_LEFT,-1,10,color)
	draw_string(font,Vector2(3,area.end.y),Num.number(low,3),HORIZONTAL_ALIGNMENT_LEFT,-1,10,color)
	var label: String="단일 시각 · "+Num.number(values[0],4) if samples.size()==1 and values[0]!=null else ("관측기 이동 시간 s · 장은 정상상태 고정" if player.dataset.metadata.time_basis=="steady_state" else "물리 시각 s")
	draw_string(font,Vector2(45,size.y-10),label,HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("c2d8e7"))
