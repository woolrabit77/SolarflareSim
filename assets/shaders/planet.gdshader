shader_type spatial;
render_mode unshaded;
uniform sampler2D surface_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D night_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cloud_map : filter_linear_mipmap, repeat_enable;
uniform bool earth = false;
uniform bool has_surface = true;
uniform vec3 sun_direction = vec3(-1.0, 0.0, 0.22);

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 light = normalize(sun_direction);
	float cosine = dot(n, light);
	float daylight = smoothstep(-0.08, 0.18, cosine);
	vec3 land = texture(surface_map, UV).rgb;
	if (!has_surface) {
		// Explicitly illustrative cratered material for an unavailable map.
		vec2 cells = UV * vec2(150.0, 75.0);
		float pit = length(fract(cells) - vec2(0.5));
		float crater = smoothstep(0.15, 0.33, pit) - smoothstep(0.33, 0.43, pit) * 0.3;
		land = vec3(0.27, 0.25, 0.23) * (0.6 + crater * 0.5);
	}
	float illumination = 0.025 + 1.12 * max(cosine, 0.0);
	vec3 color = land * illumination;
	if (earth) {
		float clouds = smoothstep(0.18, 0.83, texture(cloud_map, UV).r);
		color = mix(color, vec3(0.94) * illumination, clouds * 0.86);
		color += texture(night_map, UV).rgb * (1.0 - daylight) * 0.9;
		float ocean = smoothstep(0.015, 0.09, land.b - max(land.r, land.g));
		vec3 halfway = normalize(light + normalize(VIEW));
		color += vec3(0.65, 0.75, 0.86) * pow(max(dot(n, halfway), 0.0), 85.0) * ocean * (1.0 - clouds) * 0.6;
	}
	ALBEDO = color;
}
