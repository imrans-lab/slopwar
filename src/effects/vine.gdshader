shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color;
uniform float reach = 1.0;
uniform float age = 0.0;
uniform float pulse = 0.0;
uniform bool warmup = false;

float glow(float offset, float width) {
	float distance = offset / width;
	return exp(-distance * distance);
}

void fragment() {
	float along = 1.0 - UV.y;
	float x = along * reach;
	float y = (UV.x - .5) * .72;
	float taper = 1.0 - smoothstep(.58, 1.0, along);
	float twist = 3.2 * x - 7.0 * age;
	float stems = 0.0;
	float buds = 0.0;
	for (int i = 0; i < 3; i++) {
		float strand = y - sin(twist + float(i) * 2.0944) * .105 * taper;
		stems += glow(strand, .011 + .011 * taper);
		float joint = fract(x * 1.65 + .27 * float(i)) - .5;
		float side = i == 1 ? -1.0 : 1.0;
		buds += glow(joint, .12) * glow(strand - side * joint * .22 * taper, .035);
	}
	float flash = glow(along - (1.0 - pulse), .22) * pulse;
	float halo = glow(y, .16) * .24;
	ALBEDO = tint.rgb * (stems * (1.25 + flash * 1.9) + buds * .65 + halo);
	ALPHA = warmup ? 0.0 : smoothstep(0.0, .22, x) * (1.0 - smoothstep(.95, 1.0, along));
}
