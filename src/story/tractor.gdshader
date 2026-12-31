shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
// Soft light with a broad anchor at the towing ship and a small contact at the pod.

void fragment() {
	float width = mix(0.22, 1.0, UV.y);
	float across = abs(UV.x * 2.0 - 1.0);
	float edge = 1.0 - smoothstep(width * 0.10, width, across);
	float pulse = 0.76 + 0.24 * sin(UV.y * 30.0 + TIME * 5.0 + across * 2.3);
	ALBEDO = vec3(0.98, 0.76, 0.41);
	ALPHA = 0.52 * edge * pulse * (0.65 + 0.35 * UV.y);
}
