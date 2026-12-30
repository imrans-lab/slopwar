shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Draws the whole background: bent starlight, accretion disk and shadow.
// Light is traced through a Schwarzschild hole. Its shadow looks 2.6 times wider
// than its true radius, so the hole is scaled to make the shadow edge the gameplay horizon.

uniform bool show_hole = true;
uniform float horizon = 2.6;
uniform float time = 0.0;
uniform float disk_light = 1.0;
const float SHADOW = 2.598;
const float INNER = 2.75;
const float OUTER = 9.5;

float hash(vec3 p) {
	p = fract(p * vec3(.1031, .1030, .0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return noise(p) * .5 + noise(p * 2.1) * .27 + noise(p * 4.3) * .15 + noise(p * 8.7) * .08;
}

vec3 starfield(vec3 d) {
	vec3 colour = vec3(0.0);
	for (int layer = 0; layer < 2; layer++) {
		vec3 p = d * (layer == 0 ? 70.0 : 150.0);
		vec3 cell = floor(p);
		float seed = hash(cell + float(layer) * 71.0);
		if (seed > .985) {
			vec3 centre = cell + .3 + .4 * vec3(hash(cell + 3.1), hash(cell + 7.7), hash(cell + 13.3));
			float spot = 1.0 - smoothstep(0.0, .17, length(p - centre));
			colour += spot * mix(vec3(1.0, .75, .55), vec3(.6, .75, 1.0), hash(cell + 21.0)) * (seed - .984) * 130.0;
		}
	}
	float cloud = fbm(d * 2.6 + 4.0);
	float latitude = dot(d, normalize(vec3(.3, .8, .45)));
	float band = exp(-7.0 * latitude * latitude);
	return colour + vec3(.018, .022, .055) * cloud + vec3(.075, .035, .085) * band * cloud * cloud * 2.0;
}

// Colour in rgb and opacity in a, for light leaving the disk at p along -v.
vec4 disk(vec3 p, vec3 v) {
	float r = length(p.xz);
	float edge = smoothstep(INNER, INNER + .35, r) * (1.0 - smoothstep(OUTER * .5, OUTER, r));
	if (edge <= 0.0) return vec4(0.0);
	// Differential rotation winds noise up without limit, so two restarting copies are cross-faded.
	float spin = 3.2 * pow(r, -1.5) * (1.0 - 1.0 / r);
	float swirl = 0.0;
	for (int k = 0; k < 2; k++) {
		float phase = fract(time / 14.0 + float(k) * .5);
		float a = -spin * (phase - .5) * 14.0;
		vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p.xz;
		float turn = atan(q.y, q.x);
		vec2 wound = vec2(cos(turn + 2.6 * log(r)), sin(turn + 2.6 * log(r)));
		swirl += fbm(vec3(wound * 2.6, r * 2.4 + float(k) * 9.0)) * (1.0 - abs(phase * 2.0 - 1.0));
	}
	float dense = smoothstep(.25, .78, swirl) * edge;
	float beta = sqrt(.5 / (r - 1.0));
	vec3 along = vec3(-p.z, 0.0, p.x) / r;
	float doppler = sqrt(1.0 - beta * beta) / (1.0 + beta * dot(along, v));
	float heat = pow(INNER / r, .9) * mix(1.0, doppler, .75);
	vec3 colour = mix(vec3(.55, .07, .01), vec3(1.0, .38, .08), smoothstep(.2, .6, heat));
	colour = mix(colour, vec3(1.0, .82, .58), smoothstep(.55, 1.25, heat));
	return vec4(colour * dense * pow(heat, 2.2) * 4.2 * disk_light, clamp(dense * 1.25, 0.0, .95));
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec4 lens(vec3 v, vec3 camera) {
	float unit = horizon / SHADOW;
	vec3 p = camera / unit;
	vec3 twist = cross(p, v);
	float h2 = dot(twist, twist);
	vec3 glow = vec3(0.0);
	float clear = 1.0;
	bool swallowed = false;
	for (int i = 0; i < 320; i++) {
		float r = length(p);
		if (r < 1.0) { swallowed = true; break; }
		if (r > 30.0 && dot(p, v) > 0.0) break;
		float s = clamp(r * .07, .02, 2.5);
		vec3 q = p + v * s;
		v += -1.5 * h2 * p / pow(r, 5.0) * s;
		if (p.y * q.y < 0.0) {
			vec4 d = disk(mix(p, q, p.y / (p.y - q.y)), normalize(v));
			glow += d.rgb * clear;
			clear *= 1.0 - d.a;
		}
		p = q;
	}
	if (!swallowed) glow += starfield(normalize(v)) * clear;
	return vec4(glow, swallowed && clear > .5 ? 1.0 : 0.0);
}

void fragment() {
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, .5, 1.0);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(view.xyz / view.w, 0.0)).xyz);
	vec4 background = show_hole ? lens(v, CAMERA_POSITION_WORLD) : vec4(starfield(v), 0.0);
	ALBEDO = background.rgb;
	// The shadow hides ships that pass behind it; everything else stays at infinity.
	DEPTH = 0.0;
	if (background.a > 0.0) {
		// Placed at the far side of the hole, so nothing passing over the front is clipped.
		vec4 back = VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
		back.z -= horizon;
		vec4 clip = PROJECTION_MATRIX * back;
		DEPTH = clip.z / clip.w;
	}
}
