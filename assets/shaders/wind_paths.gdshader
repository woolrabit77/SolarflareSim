shader_type canvas_item;
render_mode unshaded;
uniform vec2 origin;
uniform float pixels_per_r=30.0;
uniform float angle=0.0;
uniform bool overview=true;
uniform vec2 source;
uniform float source_radius=80.0;
uniform float inlet_r=-18.0;
uniform float outlet_r=10.0;
uniform float half_height_r=12.0;
uniform float draw_min_r=-18.0;
uniform float draw_max_r=10.0;
uniform float lane_center_r=0.0;
uniform float planet_barrier_r=8.0;
uniform float satellite_barrier_r=0.0;
uniform vec2 satellite_position=vec2(-6.0,0.0);
uniform float phase=0.0;
uniform float solar_progress=0.0;
uniform float local_front_r=-100000.0;
uniform bool local_mode=false;
uniform int active_lines=32;
uniform bool storm_enabled=false;
uniform float storm_progress=-1.0;
uniform float storm_length=0.0;
uniform float storm_front_r=-100000.0;
uniform float storm_back_r=-100000.0;
varying float path_u;
varying float illuminated;
varying float survives;
float stream_y(float x,float lane,float radius) {
	if(radius<=0.0) { return lane; }
	float b=max(abs(lane),0.0001);
	float lo=max(b,sqrt(max(radius*radius-x*x,0.0)));
	float hi=b+radius*2.0+1.0;
	// Exterior root of psi/U=y*(1-a^2/(x^2+y^2)); a potential-flow guide.
	for(int i=0;i<16;i++) {
		float y=0.5*(lo+hi);
		float psi=y*(1.0-radius*radius/max(x*x+y*y,0.000001));
		if(psi<b) { lo=y; } else { hi=y; }
	}
	return (lane<0.0 ? -1.0 : 1.0)*0.5*(lo+hi);
}
vec2 world_path(float x,float lane) {
	// Elongated guide: nose at -a; the wake continues downstream. This is a
	// display-space ellipse, not a self-consistent magnetotail field solution.
	float y=stream_y((x-2.0*planet_barrier_r)/3.0,lane,planet_barrier_r);
	y=satellite_position.y+stream_y(x-satellite_position.x,y-satellite_position.y,satellite_barrier_r);
	return vec2(x,y);
}
vec2 to_screen(vec2 p) {
	return origin+pixels_per_r*vec2(cos(angle)*p.x-sin(angle)*p.y,-sin(angle)*p.x-cos(angle)*p.y);
}
vec2 path_position(float u,float lane) {
	float split=overview ? 0.38 : 0.0;
	if(overview && u<split) {
		float f=u/split;
		vec2 end=to_screen(world_path(inlet_r,lane));
		float sy=-lane/half_height_r*source_radius*0.5;
		vec2 begin=source+vec2(sqrt(max(source_radius*source_radius-sy*sy,0.0)),sy);
		return vec2(mix(begin.x,end.x,f),mix(begin.y,end.y,smoothstep(0.0,1.0,f)));
	}
	float x=mix(draw_min_r,draw_max_r,(u-split)/(1.0-split));
	return to_screen(world_path(x,lane));
}
void vertex() {
	int line_id=int(floor(COLOR.r*255.0+0.5))+int(floor(COLOR.g+0.5))*256;
	if(line_id>=active_lines) {
		VERTEX=vec2(-10000.0);
		path_u=0.0;
		illuminated=0.0;
		survives=0.0;
	} else {
	float u=VERTEX.x;
	float lane=lane_center_r+VERTEX.y*half_height_r;
	vec2 p=path_position(u,lane);
	vec2 direction=normalize(path_position(min(u+0.0005,1.0005),lane)-p+vec2(0.00001,0.0));
	float thickness=clamp(pow(32.0/float(active_lines),0.25),0.45,1.0);
	VERTEX=p+vec2(-direction.y,direction.x)*UV.y*thickness;
	path_u=u;
	float split=overview ? 0.38 : 0.0;
	float x=mix(draw_min_r,draw_max_r,max((u-split)/(1.0-split),0.0));
	bool quiet_here=local_mode || (u<split ? u/split<=solar_progress : x<=local_front_r);
	bool storm_here=storm_enabled && (u<split ? (u/split<=storm_progress && u/split>storm_progress-storm_length) : (x<=storm_front_r && x>storm_back_r));
	illuminated=(quiet_here || storm_here) ? 1.0 : 0.0;
	vec2 local=world_path(x,lane);
	float y_at_planet=world_path(0.0,lane).y;
	float hit_x=-sqrt(max(1.0-y_at_planet*y_at_planet,0.0));
	survives=(u>=split && abs(y_at_planet)<1.0 && x>hit_x) ? 0.0 : 1.0;
	}
}
void fragment() {
	float streak=pow(0.5+0.5*cos(path_u*100.0-phase),4.0);
	float edge=1.0-smoothstep(0.4,1.0,abs(UV.y));
	float density_alpha=clamp(sqrt(32.0/float(active_lines)),0.28,1.0);
	float alpha=mix(0.16,0.48+0.48*streak,illuminated)*edge*survives*density_alpha;
	COLOR=vec4(mix(vec3(0.9,0.53,0.17),vec3(1.0,0.85,0.45),streak),alpha);
}
