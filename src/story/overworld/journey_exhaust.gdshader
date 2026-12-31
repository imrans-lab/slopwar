shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;

uniform float thrust : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float along = (1.0 - UV.x) / max(.10, thrust);
	float width = abs(UV.y - .5);
	float pulse = .90 + .10 * sin(47.0 * along - 37.0 * TIME);
	float taper = 1.0 - smoothstep(.43, .99, along);
	float skirt = exp(-along * 2.25 - width * (5.0 + 18.0 * along)) * taper;
	float core = exp(-along * 4.6 - width * (14.0 + 12.0 * along)) * taper * pulse;
	ALBEDO = vec3(.12, .49, 1.00) * skirt * 2.2 + vec3(.69, .88, 1.00) * core * 3.6;
	ALPHA = clamp(skirt * .76 + core * .96, 0.0, 1.0) * thrust;
}
