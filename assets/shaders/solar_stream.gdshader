shader_type canvas_item;
render_mode unshaded;
uniform vec2 canvas_size;
uniform vec2 source;
uniform vec2 inlet;
uniform float source_radius = 70.0;
uniform float half_height = 260.0;
uniform float progress = 0.0;
uniform float storm_progress = -1.0;
uniform float storm_length = 0.0;
uniform float line_count = 28.0;
uniform float local_phase = 0.0;
void fragment() {
	vec2 p=UV*canvas_size;
	float start=source.x+source_radius*0.85;
	float span=max(inlet.x-start,1.0);
	float t=(p.x-start)/span;
	float width=mix(source_radius*0.50,half_height,smoothstep(0.0,1.0,t));
	float lane=(p.y-mix(source.y,inlet.y,t))/max(width,1.0);
	float grid=abs(fract((lane+1.0)*line_count*0.5)-0.5);
	float core=1.0-smoothstep(0.02,0.065,grid);
	float streak=0.25+0.75*pow(0.5+0.5*cos(t*160.0-progress*160.0-local_phase),3.0);
	bool quiet=t<=progress;
	bool storm=t<=storm_progress && t>=storm_progress-storm_length;
	float visible=t>=0.0 && t<=1.0 && abs(lane)<=1.0 && (quiet || storm) ? 1.0 : 0.0;
	vec3 color=storm ? vec3(1.0,0.29,0.14) : vec3(1.0,0.67,0.20);
	COLOR=vec4(color,core*streak*0.65*visible);
}
