extends Control
## Selected-result probe plot; cursor/readout use the published physical time.
const Lang=preload("res://scripts/ui/language.gd")
const Num=preload("res://scripts/model/number_format.gd")
var context: RefCounted
var font: Font
var rows: Array=[]
var signature: String=""
var y_low: float=0.0
var y_high: float=1.0

func update_y_range() -> void:
	var values: Array=[]
	for row in rows:
		if row.value_si!=null and is_finite(float(row.value_si)):values.append(float(row.value_si))
	if values.is_empty():y_low=0.0;y_high=1.0;return
	y_low=values.min();y_high=values.max()
	var padding: float=maxf((y_high-y_low)*0.06,maxf(absf(y_high),1e-30)*0.01)
	y_low-=padding;y_high+=padding

func _ready() -> void:
	font=Lang.font();custom_minimum_size=Vector2(320,124)

func _process(_delta: float) -> void:
	if not is_visible_in_tree() or context==null:return
	# A moving observer cursor does not change the already sampled track series.
	var key: String=context.source_key()+":"+context.quantity+":"+str(context.shell.research_player.probe if context.is_mhd() else context.probe_m)
	if not context.is_research():key+=":"+str(context.display_time())
	if key!=signature:signature=key;rows=context.graph_rows()
	queue_redraw()

func _draw() -> void:
	if font==null or context==null:return
	var area:=Rect2(70,32,maxf(size.x-100,10),maxf(size.y-68,10))
	draw_rect(area,Color("273c50"),false)
	var unit: String=context.palette.unit(context.quantity)
	draw_string(font,Vector2(12,20),"선택 결과 · 같은 관측점 · "+context.palette.LABELS[context.quantity]+" ("+unit+")",HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("d8e9f4"))
	if context.is_observation():
		draw_string(font,Vector2(85,70),"관측 입력의 각 물리량은 위 공통 화면에 표시됩니다. 공간장 반응은 제공되지 않습니다.",HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("adc6d5"));return
	var bounds: Dictionary=context.palette.ranges[context.quantity]
	update_y_range()
	var first: float=rows[0].time_s if not rows.is_empty() else 0.0
	var last: float=rows[-1].time_s if not rows.is_empty() else first
	var previous:=Vector2.ZERO;var connected: bool=false
	for row in rows:
		if row.value_si==null or not is_finite(float(row.value_si)):connected=false;continue
		var fraction: float=(row.value_si-y_low)/(y_high-y_low)
		var point:=Vector2(area.position.x+area.size.x*(row.time_s-first)/maxf(last-first,1.0),area.end.y-area.size.y*fraction)
		var color: Color=context.palette.color(row.value_si,bounds.low,bounds.high,bounds.log)
		if connected:draw_line(previous,point,color,1.6,true)
		else:draw_circle(point,2,color)
		previous=point;connected=true
	var cursor: float=area.position.x+area.size.x*clampf((context.graph_time()-first)/maxf(last-first,1.0),0,1)
	draw_line(Vector2(cursor,area.position.y),Vector2(cursor,area.end.y),Color("ffd181"),1.3)
	var factor: float=context.palette.factor(context.quantity)
	draw_string(font,Vector2(5,area.position.y+11),Num.number(y_high/factor,3),HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("9ab4c6"))
	draw_string(font,Vector2(5,area.end.y),Num.number(y_low/factor,3),HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("9ab4c6"))
	var point: Dictionary=context.sample_display()
	var value: String="자료 없음" if point.value_si==null else Num.number(point.value_si/factor,5)+" "+unit
	draw_string(font,Vector2(70,size.y-10),context.time_label()+" · "+value+" · 색: 지도와 같은 범위 / 세로축: 자료 범위",HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("c7dce9"))
