shader_type canvas_item;
render_mode unshaded;
uniform float visual_phase = 0.0;

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1,0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0,1), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1,1), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a,b,f.x), mix(c,d,f.x), f.y);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 4.0;
	float r = length(p);
	vec3 color;
	float alpha;
	if (r < 1.0) {
		float z = sqrt(max(1.0-r*r, 0.0));
		vec2 sphere = vec2(atan(p.x,z), asin(clamp(p.y,-1.0,1.0)));
		float grain = noise(sphere*48.0 + visual_phase*0.025);
		float large = noise(sphere*12.0 - visual_phase*0.008);
		float limb = 0.48 + 0.52*pow(z,0.4);
		color = mix(vec3(1.0,0.20,0.015), vec3(1.0,0.80,0.25), grain*0.65 + large*0.35)*limb;
		alpha = 1.0;
	} else {
		float rays = 0.7 + 0.3*sin(atan(p.y,p.x)*31.0+noise(p*6.0)*3.0);
		alpha = exp(-(r-1.0)*5.5)*0.62*rays*(1.0-smoothstep(1.75,2.0,r));
		color = vec3(1.0,0.34,0.04);
	}
	COLOR = vec4(color, alpha);
}
