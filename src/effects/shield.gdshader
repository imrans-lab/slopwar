shader_type spatial;
render_mode unshaded, blend_add, cull_back, shadows_disabled, depth_draw_never;
// A bubble that is bright at its rim and nearly clear in the middle.

uniform vec3 colour : source_color = vec3(0.35, 0.65, 1.0);
uniform float strength = 1.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = colour * (rim * 2.4 + 0.05) * strength;
}
