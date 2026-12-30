shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color;
uniform float intensity = 0.0;
uniform float inner = 0.0;

void fragment() {
	float radius = length(UV * 2.0 - 1.0);
	float outside = 1.0 - smoothstep(.27, 1.0, radius);
	float inside = inner > 0.0 ? smoothstep(inner, inner + .19, radius) : 1.0;
	ALBEDO = tint.rgb;
	ALPHA = intensity * inside * outside;
}
