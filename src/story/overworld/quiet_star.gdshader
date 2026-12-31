shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;

uniform vec4 tint : source_color = vec4(1.0, .7, .35, 1.0);
uniform float age = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float angle = atan(p.y, p.x);
	float rim = .55 + .16 * sin(7.0 * angle + age * .14) + .11 * sin(19.0 * angle - age * .2);
	float falloff = 1.0 - smoothstep(.32, .82, r);
	float air = falloff * falloff * rim;
	float body = 1.0 - smoothstep(.31, .345, r);
	float filaments = sin(p.x * 51.0 + age * .31 + sin(p.y * 18.0) * 3.0);
	vec3 hot = mix(tint.rgb, vec3(1.0, .96, .91), .36 + .12 * filaments);
	ALBEDO = hot * body * (.80 + .14 * filaments) + tint.rgb * air * .46;
	ALPHA = max(body, air);
}
