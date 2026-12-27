shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 tint : source_color;
const int SAMPLES = 26;
uniform vec2 path[SAMPLES];
uniform vec4 flight; // heading, own time, redshift, fade
varying vec2 point;

void vertex() {
	int row = int(round(UV.y * float(SAMPLES)));
	int i = max(row - 1, 0);
	vec2 ahead = vec2(cos(flight.x), sin(flight.x));
	vec2 d = path[max(i - 1, 0)] - path[min(i + 1, SAMPLES - 1)];
	if (i > 0 && length(d) > .001) ahead = normalize(d);
	float y = (UV.x - .5) * 1.12;
	float front = row == 0 ? .56 : 0.0;
	VERTEX.xz = path[i] + front * ahead + y * vec2(-ahead.y, ahead.x);
	float behind = length(path[0] - path[1]) + .18 * float(i - 1);
	point = vec2(i == 0 ? -front : behind, y);
}

float soft(float v) {
	return exp(-v*v);
}

void fragment() {
	float x = point.x;
	float y = point.y;
	float r = length(point);
	float t = flight.y;
	float life = 1.0 - smoothstep(.0, 4.32, x);
	float wake = smoothstep(.0, .11, x) * life;
	float pulse = 1.0 + .08 * sin(14.0 * t);
	float core;
	float light;
	// A sharp four-point flare with a continuous, tapering wake.
	core = 7.0 * soft(r / (.072 * pulse)) + 2.4 * soft(y/.015) * soft(x/.3)
		+ 1.8 * soft(x/.016) * soft(y/.17);
	light = 2.0 * soft(r/.16) + wake * (2.6 * soft(y/(.009 + .028*life)) + .25 * soft(y/.105));
	vec3 colour = mix(tint.rgb, vec3(1.0,.012,.001), flight.z);
	ALBEDO = mix(vec3(1.0), colour, flight.z) * core + colour * (light + .23 * soft(r/.31));
	ALPHA = (1.0 - flight.w) * (1.0 - .75 * flight.z);
}
