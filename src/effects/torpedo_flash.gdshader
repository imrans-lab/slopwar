shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;

uniform vec4 tint : source_color;
uniform float progress;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y,p.x);
	float spokes = pow(abs(cos(a*5.0 + .45*sin(a*7.0))), 12.0);
	float ring = (r - .1 - .65 * sqrt(progress)) / .047;
	float rays = exp(-r * (7.0 - 3.5 * spokes));
	ALBEDO = tint.rgb * (8.0 * rays + 1.8 * exp(-ring*ring)) + vec3(7.0 * exp(-r*14.0));
	ALPHA = (1.0 - progress) * (1.0 - smoothstep(.7,1.0,r));
}
