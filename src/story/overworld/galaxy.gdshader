shader_type canvas_item;
// Soft-edged points share one mesh draw.

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	COLOR.a *= 1.0 - smoothstep(0.12, 1.0, r);
}
