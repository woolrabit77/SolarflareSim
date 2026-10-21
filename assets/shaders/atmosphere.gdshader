shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never;
uniform vec4 atmosphere_color : source_color = vec4(0.12, 0.43, 1.0, 0.7);
void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 4.0);
	float sun = max(dot(normalize(-NORMAL), normalize(vec3(-1.0, 0.0, 0.22))), 0.08);
	ALBEDO = atmosphere_color.rgb * rim * (0.3 + sun);
	ALPHA = rim * atmosphere_color.a;
}
