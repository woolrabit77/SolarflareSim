uniform float field_min_t = 0.000000001;
uniform float field_max_t = 0.0001;
uniform bool logarithmic = true;
vec3 spectrum(float f) {
	vec3 p = abs(fract(vec3(0.72*(1.0-f))+vec3(0.0,0.6666667,0.3333333))*6.0-3.0);
	return 0.95*mix(vec3(1.0),clamp(p-1.0,0.0,1.0),0.9);
}
float strength_fraction(float log_t) {
	float lo = log(max(field_min_t,1e-30));
	float hi = log(max(field_max_t,field_min_t*1.0001));
	return clamp(logarithmic ? (log_t-lo)/(hi-lo) : (exp(log_t)-field_min_t)/(field_max_t-field_min_t),0.0,1.0);
}
