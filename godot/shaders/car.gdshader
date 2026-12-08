// A car's paint, mud and life (the web game's src/render/mud.ts and carShader.ts): parts modelled in the paint key
// colour (magenta) take the car's own paint; mud splashed up from the wheels, thickest low down, in blotches, that
// dissolves as `clean` rises, with a dull film over the rest; soap foam while it's washed; brake lights, indicators
// and headlights that glow; clean paint and glass catch the light and the sky.
// Colours are written as the models' vertex colours are (sRGB-encoded): the Compatibility renderer lights in that
// space, so a colour from the web game goes in as its hex value.
shader_type spatial;
render_mode cull_back;

uniform vec3 paint = vec3(0.79, 0.81, 0.84);
uniform vec3 mud_color = vec3(0.54, 0.42, 0.28);
// Mud shows where the mud field is above this (raised as the car gets cleaner; 9 = none at all).
uniform float clean = 9.0;
// Height of the model, so mud can splash up from the bottom.
uniform float top = 1.3;
// Soap foam, 0..1: builds up while washing, rinsed off at the end.
uniform float foam = 0.0;
uniform float brake = 0.0;
uniform float blink_left = 0.0;
uniform float blink_right = 0.0;
uniform float lights = 0.35;
// Where this mesh sits in the car at rest (the wheels are their own meshes), so the mud is worked out in the car's
// space and turns with a wheel.
uniform mat4 to_car = mat4(1.0);

varying vec3 mud_pos;

float mud_hash(vec3 p) { return fract(sin(dot(p, vec3(17.1, 113.5, 71.7))) * 43758.5453); }
float mud_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(mud_hash(i), mud_hash(i + vec3(1, 0, 0)), f.x), mix(mud_hash(i + vec3(0, 1, 0)), mud_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(mud_hash(i + vec3(0, 0, 1)), mud_hash(i + vec3(1, 0, 1)), f.x), mix(mud_hash(i + vec3(0, 1, 1)), mud_hash(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	mud_pos = (to_car * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 albedo = COLOR.rgb;
	// The web game's tests on the colour are on its linear values.
	vec3 lin = to_linear(COLOR.rgb);
	float gloss = 0.2;
	float glass = 0.0;
	float painted = 0.0;
	float lum = dot(lin, vec3(0.3, 0.59, 0.11));
	if (lin.b > lin.r + 0.04 && lum < 0.2) {
		gloss = 1.1;
		glass = 1.0;
	} else if (lum > 0.6) {
		gloss = 0.6;
	}
	if (lin.r > 0.9 && lin.g < 0.1 && lin.b > 0.9) {
		albedo = paint;
		gloss = 1.0;
		painted = 1.0;
	}
	vec3 glow = vec3(0.0);
	if (abs(lin.r - 0.687) < 0.02 && lin.g < 0.02 && abs(lin.b - 0.034) < 0.012) glow = vec3(1.0, 0.35, 0.3) * (0.12 + 0.9 * brake);
	else if (lin.r > 0.97 && abs(lin.g - 0.381) < 0.02 && lin.b < 0.05) glow = vec3(1.0, 0.7, 0.1) * (mud_pos.x > 0.0 ? blink_left : blink_right);
	else if (lin.r > 0.97 && lin.g > 0.9 && abs(lin.b - 0.687) < 0.03) glow = vec3(1.0, 0.98, 0.9) * lights;
	float low = 1.0 - clamp(mud_pos.y / top, 0.0, 1.0);
	float drip = mud_noise(vec3(mud_pos.x * 9.0, mud_pos.y * 1.3, mud_pos.z * 9.0));
	float n = mud_noise(mud_pos * 2.6) * 0.55 + mud_noise(mud_pos * 8.0) * 0.2 + drip * 0.25;
	float field = n * 0.75 + low * low * 0.7;
	float mask = smoothstep(clean - 0.03, clean + 0.03, field);
	vec3 tone = mud_color * (0.75 + 0.4 * mud_noise(mud_pos * 15.0));
	// A dull, dusty film until washed.
	float film = clamp(1.25 - clean, 0.0, 1.0) * 0.55;
	albedo = mix(albedo, mix(albedo, mud_color, 0.45), film);
	albedo = mix(albedo, tone, mask * 0.95);
	gloss *= (1.0 - mask) * (1.0 - film * 1.6);
	// Foam: white suds in bubbly clumps, thickest on top.
	float foam_n = mud_noise(mud_pos * 16.0) * 0.65 + mud_noise(mud_pos * 36.0) * 0.35 + (1.0 - low) * 0.25;
	float foam_mask = smoothstep(1.08 - foam * 0.42, 1.13 - foam * 0.42, foam_n) * step(0.001, foam);
	albedo = mix(albedo, vec3(0.99, 0.99, 1.0), foam_mask * 0.92);
	gloss *= 1.0 - foam_mask;
	ALBEDO = albedo;
	METALLIC = 0.0;
	ROUGHNESS = mix(0.95, 0.25, clamp(gloss, 0.0, 1.0));
	SPECULAR = 0.5 * clamp(gloss, 0.0, 1.1);
	// The sky in the glass and a sheen along the paint's edges.
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	EMISSION = glow * (1.0 - mask * 0.8) + vec3(0.81, 0.9, 0.97) * (glass * (0.04 + 0.22 * fres) + painted * 0.14 * fres) * (1.0 - mask);
}
