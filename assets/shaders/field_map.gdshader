shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/field_palette.gdshaderinc"
uniform vec2 canvas_size;
uniform vec2 origin;
uniform float pixels_per_r = 30.0;
uniform float angle = 0.0;
uniform float inlet_r = -18.0;
uniform bool map_enabled = true;
uniform bool trajectory_pass = false;
varying vec2 canvas_pixel;
uniform bool pressure_enabled = true;
uniform float boundary_r = 8.0;
uniform bool pressure_present = false;
uniform vec3 planet_moment_b;
uniform vec3 satellite_moment_b;
uniform vec3 satellite_axis = vec3(0.0,1.0,0.0);
uniform vec2 satellite_position;
uniform float satellite_radius_r = 0.0157;
uniform float toroid_factor = 0.0;
uniform int geometry = 0;
uniform bool planet_enabled = true;
uniform bool satellite_enabled = true;
uniform vec3 quiet_b;
uniform vec3 storm_b;
uniform bool solar_mode = true;
uniform float quiet_front_r = -1000000.0;
uniform float storm_front_r = -1000000.0;
uniform float storm_back_r = -1000001.0;
uniform bool storm_enabled = false;
uniform int custom_count = 0;
uniform vec4 custom_positions[32];
uniform vec3 custom_moments[32];
vec3 dipole(vec3 r, vec3 m, float core) {
	float d = length(r);
	if(d<core) { return 2.0*m/(core*core*core); }
	vec3 n=r/max(d,1e-20);
	return (3.0*n*dot(m,n)-m)/(d*d*d);
}
vec3 artificial(vec3 r) {
	if(geometry==0) { return dipole(r,satellite_moment_b,satellite_radius_r); }
	if(geometry==2) {
		vec3 o=satellite_axis*satellite_radius_r*1.5;
		return dipole(r+o,satellite_moment_b,satellite_radius_r*0.5)+dipole(r-o,-satellite_moment_b,satellite_radius_r*0.5);
	}
	if(geometry==1) {
		float z=dot(r,satellite_axis);
		vec3 radial=r-satellite_axis*z;
		float rho=length(radial);
		if(rho>1e-20 && pow(rho-satellite_radius_r,2.0)+z*z<=pow(satellite_radius_r*0.25,2.0)) {
			return toroid_factor*cross(satellite_axis,radial)/(rho*rho);
		}
		return vec3(0.0);
	}
	vec3 result=vec3(0.0);
	for(int i=0;i<32;i++) {
		if(i>=custom_count) { break; }
		result+=dipole(r-vec3(custom_positions[i].xy,0.0),custom_moments[i],custom_positions[i].z);
	}
	return result;
}
void vertex() { canvas_pixel=VERTEX; }
void fragment() {
	vec2 q=((trajectory_pass ? canvas_pixel : UV*canvas_size)-origin)/pixels_per_r;
	vec2 p=vec2(cos(angle)*q.x-sin(angle)*q.y,-sin(angle)*q.x-cos(angle)*q.y);
	vec3 b=vec3(0.0);
	if(planet_enabled) { b+=dipole(vec3(p,0.0),planet_moment_b,1.0); }
	if(satellite_enabled) { b+=artificial(vec3(p-satellite_position,0.0)); }
	bool storm=storm_enabled && p.x<=storm_front_r && p.x>storm_back_r;
	if(!solar_mode || p.x<=quiet_front_r || storm) { b+=storm ? storm_b : quiet_b; }
	float f=strength_fraction(log(max(length(b),1e-30)));
	float alpha=map_enabled ? (0.05+f*0.19)*smoothstep(inlet_r-1.5,inlet_r+1.5,p.x) : 0.0;
	if(trajectory_pass) { alpha=0.82; }
	vec3 color=spectrum(f);
	// A separately labelled pressure-balance silhouette, never used as a force.
	if(pressure_enabled && pressure_present && boundary_r>1.0) {
		float y_extent=boundary_r*sqrt(max(1.0+p.x/boundary_r,0.0))*1.45;
		float envelope=p.x>=-boundary_r ? exp(-pow((abs(p.y)-y_extent)*0.9,2.0)) : 0.0;
		float tail=exp(-pow(p.y/max(boundary_r*0.33,0.01),2.0))*smoothstep(0.0,boundary_r,p.x);
		float shape=max(envelope*0.10,tail*0.07);
		if(shape>alpha) { color=vec3(0.12,0.72,0.8); alpha=shape; }
	}
	COLOR=vec4(color,alpha);
}
