shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/field_palette.gdshaderinc"
uniform vec2 origin;
uniform float pixels_per_r = 30.0;
uniform float angle = 0.0;
uniform float phase = 0.0;
void vertex() {
	vec2 p = VERTEX;
	VERTEX = origin + pixels_per_r*vec2(cos(angle)*p.x-sin(angle)*p.y,-sin(angle)*p.x-cos(angle)*p.y);
}
void fragment() {
	float pulse = pow(0.5+0.5*cos(UV.x*2.3-phase),5.0);
	COLOR = vec4(spectrum(strength_fraction(UV.y)),0.38+0.5*pulse);
}
