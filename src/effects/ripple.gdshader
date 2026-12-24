shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
// A ring that spreads across the field when a window snaps shut.

uniform float age = 0.0;  // 0 to 1.
uniform vec3 colour : source_color = vec3(0.7, 0.4, 1.0);

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float ring = exp(-abs(r - age * 0.9) * mix(40.0, 18.0, age));
	float flash = exp(-r * 9.0) * pow(1.0 - age, 6.0) * 4.0;
	ALBEDO = colour * (ring * 1.6 * pow(1.0 - age, 1.6) + flash) * (1.0 - smoothstep(0.9, 1.0, r));
}
