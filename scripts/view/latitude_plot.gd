extends Control
const Num=preload("res://scripts/model/number_format.gd")
const Lang=preload("res://scripts/ui/language.gd")
var sim: RefCounted
var metric: String="particle_flux_m2_s"
var font: Font

func _ready() -> void:
	font=Lang.font()
	custom_minimum_size=Vector2(330,235)

func _draw() -> void:
	if sim==null or font==null:return
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.025,0.045,0.07,0.90))
	var off: Array=sim.off.latitude_rows()
	var on: Array=sim.on.latitude_rows()
	var box:=Rect2(60,32,size.x-78,size.y-75)
	var max_value: float=0
	var samples: int=0
	for rows in [off,on]:
		for item in rows:
			if is_finite(float(item[metric])):max_value=maxf(max_value,item[metric])
			samples+=int(item.samples)
	draw_line(box.position,Vector2(box.position.x,box.end.y),Color("7791a7"))
	draw_line(Vector2(box.position.x,box.end.y),box.end,Color("7791a7"))
	var unit: String={"particle_flux_m2_s":"개/m²/s","energy_flux_w_m2":"W/m²","samples":"표본 수"}[metric]
	draw_string(font,Vector2(12,20),"위도별 표면 도달 · "+unit,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("d9ebf6"))
	if max_value>0:
		var width: float=box.size.x/18.0
		for i in range(18):
			for branch in range(2):
				var value: float=(off if branch==0 else on)[i][metric]
				if not is_finite(value):continue
				var height: float=value/max_value*box.size.y
				draw_rect(Rect2(box.position.x+(i+0.15+branch*0.35)*width,box.end.y-height,width*0.30,height),Color("8192a9") if branch==0 else Color("58dfc4"))
	else:
		draw_string(font,box.position+Vector2(18,65),"아직 표면 도달 표본이 없습니다",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("a8bfd0"))
	for tick in [-90,-45,0,45,90]:
		var x: float=box.position.x+(tick+90.0)/180.0*box.size.x
		draw_string(font,Vector2(x-10,box.end.y+20),str(tick)+"°",HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color("9eb4c7"))
	draw_string(font,Vector2(4,box.position.y+10),Num.number(max_value,2),HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color("a8bfd0"))
	draw_string(font,Vector2(12,size.y-8),"회색 OFF · 민트 ON · 표본 %d개 (두 분기 합계)" % samples,HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("91adbf"))
