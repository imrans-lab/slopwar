shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform float beta = 0.0;
uniform float flight = 0.0;
uniform float distance_travelled = 0.0;
uniform int departure_kind = 0;
uniform int arrival_kind = 0;
uniform vec4 departure_tint : source_color = vec4(1.0);
uniform vec4 arrival_tint : source_color = vec4(1.0);

float hash(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * vec3(.1031, .0973, .1099));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

vec3 stars(vec2 p, float layer, vec3 tint, float motion, float density, float streak) {
	vec2 cell = floor(p);
	float seed = hash(cell + vec2(layer));
	float variety = hash(cell + vec2(layer + 61.9, 15.2));
	vec2 tip = vec2(hash(cell + layer + 7.2), hash(cell + layer + 48.7)) * .88 + .06;
	vec2 drift = fract(p) - tip;
	float tail = 1.0 + motion * streak * pow(variety, 2.5);
	drift.x /= tail;
	float size = mix(.024, .073, variety);
	float radius = length(drift);
	float light = 1.0 - smoothstep(size * .22, size, radius);
	light += (1.0 - smoothstep(size * .60, size * 2.55, radius)) * pow(variety, 5.0) * .23;
	float cluster = .72 + .28 * hash(floor(p / 6.0) + layer);
	vec3 local_tint = tint * mix(vec3(.86, .95, 1.07), vec3(1.11, .99, .86), variety);
	return local_tint * (light * step(density, seed) * cluster * (.30 + variety * .59));
}

vec3 sun(vec2 p, vec3 tint, float scale) {
	p /= scale;
	float radius = length(p);
	float body = 1.0 - smoothstep(.014, .021, radius);
	float aura = exp(-radius * 9.5) * .79 + exp(-radius * 43.0);
	float spike = exp(-abs(p.x) * 185.0 - abs(p.y) * 15.0)
		+ exp(-abs(p.y) * 185.0 - abs(p.x) * 15.0);
	return tint * (aura + .18 * spike) + mix(tint, vec3(1.0), .76) * body;
}

vec3 landmark(vec2 p, int kind, vec3 tint) {
	if (kind == 0 || kind == 1) {
		return vec3(0.0);
	}
	if (kind == 2) {
		vec2 disk = vec2(p.x, (p.y + p.x * .34) * 2.05);
		float r = length(disk);
		float arc = exp(-abs(r - .060) * 77.0);
		float glow = exp(-r * 13.0) * smoothstep(.032, .053, r);
		float rim = exp(-abs(length(p) - .039) * 105.0);
		return tint * (arc * .72 + glow * .49 + rim * .26);
	}
	if (kind == 3) {
		vec3 rocks = vec3(0.0);
		for (int i = 0; i < 8; i++) {
			float turn = float(i) * 2.4;
			vec2 at = vec2(cos(turn), sin(turn)) * (.028 + float(i) * .015);
			vec2 rock = p - at;
			float edge = max(abs(rock.y) * .81, abs(rock.x) + abs(rock.y) * .39);
			float size = .023 - float(i) * .0014;
			rocks += tint * (.22 + .38 * step(rock.x, rock.y))
				* (1.0 - smoothstep(size * .82, size, edge));
		}
		return rocks;
	}
	if (kind == 5) {
		return sun(p + vec2(.019, .025), tint, .81)
			+ sun(p - vec2(.039, .010), vec3(.70, .84, 1.0), .62);
	}
	return sun(p, tint, 1.0);
}

void fragment() {
	vec2 screen = SCREEN_UV;
	vec2 look = (screen - .5) * vec2(53.0, 35.0);
	vec2 flow = look;
	flow.x += .0145 * beta * look.x * look.x;
	flow.x += distance_travelled;
	float forward = smoothstep(-20.0, 20.0, look.x);
	vec3 red = vec3(.98, .24, .16);
	vec3 blue = vec3(.38, .61, 1.0);
	vec3 shifted = mix(red, blue, forward);
	vec3 tint = mix(vec3(.84, .90, 1.0), shifted, beta * .78);
	vec3 points = stars(flow * 1.58 + vec2(8.7, 22.1), 43.0, tint, beta, .74, .9) * .33;
	vec3 bright = stars(flow * .91 + vec2(5.6, -4.2), 12.0, tint, beta, .844, 3.2) * .81;
	vec3 streaks = stars(flow * vec2(.72, 1.19) + vec2(-3.2, 4.7), 26.0, tint, beta, .944, 11.5);
	vec2 end_left = (screen - vec2(-.034, .56)) * vec2(4.0, 2.77);
	vec2 end_right = (screen - vec2(1.055, .46)) * vec2(4.10, 2.47);
	vec3 left_glow = red * red * exp(-dot(end_left, end_left) * 1.24);
	vec3 right_glow = blue * blue * exp(-dot(end_right, end_right) * 1.13);
	vec3 sky = vec3(.009, .014, .031) + (points + bright + streaks) * mix(1.0, .54 + .58 * forward, beta);
	sky += (left_glow * .125 + right_glow * .18) * smoothstep(.25, .86, beta);
	vec2 aspect = vec2(1.78, 1.0);
	if (flight < .23) {
		vec2 p = (screen - vec2(.12 - .99 * flight, .48)) * aspect;
		sky += landmark(p, departure_kind, departure_tint.rgb) * (1.0 - smoothstep(.08, .23, flight));
	}
	if (flight > .77) {
		vec2 p = (screen - vec2(.88 + .99 * (1.0 - flight), .45)) * aspect;
		sky += landmark(p, arrival_kind, arrival_tint.rgb) * smoothstep(.77, .97, flight);
	}
	ALBEDO = sky;
}
