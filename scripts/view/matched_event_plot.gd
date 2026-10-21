extends Control
const Lang=preload("res://scripts/ui/language.gd")
const Num=preload("res://scripts/model/number_format.gd")
const Event=preload("res://scripts/model/matched_event.gd")
var event: RefCounted
var metric: String="b"
var font: Font
const COLORS=[Color("75dfd0"),Color("ffbf69"),Color("8998b2")]

func _ready() -> void:
	custom_minimum_size=Vector2(300,230)
	font=Lang.font()

func _draw() -> void:
	if font==null:return
	draw_rect(Rect2(Vector2.ZERO,size),Color("07121e"))
	if event==null or event.rows.is_empty():return
	var area:=Rect2(45,45,maxf(size.x-60,20),size.y-83)
	var low: float=INF;var high: float=-INF
	for r in event.rows:
		if not r.valid:continue
		for source in ["observed","modeled","baseline"]:
			var value: Variant=Event.value(r[source],metric)
			if value==null:continue
			low=minf(low,value*Event.METRICS[metric][0]);high=maxf(high,value*Event.METRICS[metric][0])
	if not is_finite(low):return
	var padding: float=maxf((high-low)*0.08,0.1)
	low-=padding;high+=padding
	draw_rect(area,Color("365064"),false)
	var first: float=event.rows[0].time_s;var last: float=event.rows[-1].time_s
	for j in range(3):
		var previous:=Vector2.ZERO;var connected: bool=false
		var source: String=["observed","modeled","baseline"][j]
		for r in event.rows:
			var value: Variant=Event.value(r[source],metric) if r.valid else null
			if value==null:connected=false;continue
			var point:=Vector2(area.position.x+area.size.x*(r.time_s-first)/maxf(last-first,1),area.end.y-area.size.y*(value*Event.METRICS[metric][0]-low)/(high-low))
			if connected:draw_line(previous,point,COLORS[j],1.8,true)
			draw_circle(point,2,COLORS[j]);previous=point;connected=true
	var labels: Array=event.metadata.get("curve_labels",["MMS 관측","GAMERA","기존 기본장"])
	for i in range(3):draw_string(font,Vector2(10+i*(size.x/3),23),labels[i],HORIZONTAL_ALIGNMENT_LEFT,-1,11,COLORS[i])
	draw_string(font,Vector2(2,area.position.y+10),Num.number(high,3),HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color("c2d8e7"))
	draw_string(font,Vector2(2,area.end.y),Num.number(low,3),HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color("c2d8e7"))
	var first_stamp: String=Time.get_datetime_string_from_unix_time(int(first))
	var last_stamp: String=Time.get_datetime_string_from_unix_time(int(last))
	draw_string(font,Vector2(45,size.y-13),first_stamp.replace("T"," · ")+" → "+last_stamp.substr(11)+" UTC",HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("c2d8e7"))
