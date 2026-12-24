shader_type spatial;
render_mode cull_disabled;
// Ship surface that can be cut off at a hyperspace window, with a glowing cut edge,
// and red-shifted until it vanishes at the event horizon.

uniform vec3 colour : source_color = vec3(0.5);
uniform float metal = 0.0;
uniform float rough = 0.5;
uniform float coat = 0.0;
uniform vec3 glow : source_color = vec3(0.0);
uniform float glow_energy = 0.0;
uniform vec3 cut_point;
uniform vec3 cut_normal;  // Points at the side that is hidden. Zero means no cut.
uniform vec3 cut_colour : source_color = vec3(0.75, 0.35, 1.0);

uniform float shift = 0.0;  // 0 normal, 1 fully reddened.
uniform float fade = 0.0;  // 1 is gone.

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float past = dot(world - cut_point, cut_normal);
	bool cutting = dot(cut_normal, cut_normal) > 0.5;
	if (cutting && past > 0.0) discard;
	ALBEDO = colour;
	METALLIC = metal;
	ROUGHNESS = rough;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = 0.12;
	EMISSION = glow * glow_energy;
	if (cutting) EMISSION += cut_colour * 7.0 * smoothstep(-0.16, 0.0, past);
	// The inside of the hull shows only at the cut, so fill it with window light.
	if (!FRONT_FACING && cutting) {
		ALBEDO = vec3(0.0);
		EMISSION = cut_colour * 5.0;
	}
	float light = dot(ALBEDO + EMISSION * 0.15, vec3(0.3, 0.5, 0.2));
	ALBEDO = mix(ALBEDO, vec3(light, light * 0.09, 0.0), shift) * (1.0 - fade);
	EMISSION = mix(EMISSION, vec3(1.0, 0.07, 0.01) * (0.25 + light * 2.6), shift) * (1.0 - fade);
	SPECULAR = 0.5 * (1.0 - fade);
	float grain = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
	if (grain < smoothstep(0.55, 1.0, fade)) discard;
}
