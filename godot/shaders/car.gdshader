// A car's paint, mud and life (the web game's src/render/mud.ts and carShader.ts): parts modelled in the paint key
// colour (magenta) take the car's own paint; mud splashed up from the wheels, thickest low down, in blotches, that
// dissolves as `clean` rises, with a dull film over the rest; soap foam while it's washed; brake lights, indicators
// and headlights that glow; clean paint and glass catch the light and the sky.
// The car is one mesh, body and wheels (CarView merges them), so it's drawn in one go: each wheel's vertices carry
// its number in their colour's alpha, and roll and steer here about the wheel's centre.
// Colours are written as the models' vertex colours are (sRGB-encoded): the Compatibility renderer lights in that
// space, so a colour from the web game goes in as its hex value.
// Cheap enough for a phone: the noise is read from a small 3D texture of random values (one read, not eight hashes),
// what each part of the car is (paint, glass, a light) is worked out per vertex, and the mud and foam are skipped on
// a clean or dry car (the sun's shadows draw every car twice in the Compatibility renderer).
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
// The wheels' roll (radians) and the front ones' steer, and where each wheel's centre is in the car.
uniform float spin = 0.0;
uniform float steer = 0.0;
uniform vec3 wheel_at[4];
// Random values on a 64-cube lattice, repeating (CarView.noise()).
uniform highp sampler3D noise_tex : filter_linear, repeat_enable;

// Where the vertex is in the car at rest (so the mud turns with a wheel).
varying vec3 mud_pos;
varying vec3 base_albedo;
varying vec3 glow;
// x: gloss, y: glass, z: painted.
varying vec3 surface;

// Value noise: the lattice's random values, blended smoothly (the texture's own blending, at smoothed positions).
float mud_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return texture(noise_tex, (i + f + 0.5) / 64.0).r;
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	mud_pos = VERTEX;
	int wheel = int(round(COLOR.a * 10.0)) - 1;
	if (wheel >= 0 && wheel < 4) {
		vec3 c = wheel_at[wheel];
		float s = sin(spin);
		float k = cos(spin);
		mat3 r = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, k, s), vec3(0.0, -s, k));
		if (c.z > 0.0) {
			float ss = sin(steer);
			float ks = cos(steer);
			r = mat3(vec3(ks, 0.0, -ss), vec3(0.0, 1.0, 0.0), vec3(ss, 0.0, ks)) * r;
		}
		VERTEX = c + r * (VERTEX - c);
		NORMAL = r * NORMAL;
	}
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
	glow = vec3(0.0);
	if (abs(lin.r - 0.687) < 0.02 && lin.g < 0.02 && abs(lin.b - 0.034) < 0.012) glow = vec3(1.0, 0.35, 0.3) * (0.12 + 0.9 * brake);
	else if (lin.r > 0.97 && abs(lin.g - 0.381) < 0.02 && lin.b < 0.05) glow = vec3(1.0, 0.7, 0.1) * (mud_pos.x > 0.0 ? blink_left : blink_right);
	else if (lin.r > 0.97 && lin.g > 0.9 && abs(lin.b - 0.687) < 0.03) glow = vec3(1.0, 0.98, 0.9) * lights;
	base_albedo = albedo;
	surface = vec3(gloss, glass, painted);
}

void fragment() {
	vec3 albedo = base_albedo;
	float gloss = surface.x;
	float low = 1.0 - clamp(mud_pos.y / top, 0.0, 1.0);
	float mask = 0.0;
	// A clean car has no mud at all (as `clean` = 9 gave before): skipped.
	if (clean < 5.0) {
		float drip = mud_noise(vec3(mud_pos.x * 9.0, mud_pos.y * 1.3, mud_pos.z * 9.0));
		float n = mud_noise(mud_pos * 2.6) * 0.55 + mud_noise(mud_pos * 8.0) * 0.2 + drip * 0.25;
		float field = n * 0.75 + low * low * 0.7;
		mask = smoothstep(clean - 0.03, clean + 0.03, field);
		vec3 tone = mud_color * (0.75 + 0.4 * mud_noise(mud_pos * 15.0));
		// A dull, dusty film until washed.
		float film = clamp(1.25 - clean, 0.0, 1.0) * 0.55;
		albedo = mix(albedo, mix(albedo, mud_color, 0.45), film);
		albedo = mix(albedo, tone, mask * 0.95);
		gloss *= (1.0 - mask) * (1.0 - film * 1.6);
	}
	// Foam: white suds in bubbly clumps, thickest on top (only while it's being washed).
	if (foam > 0.0) {
		float foam_n = mud_noise(mud_pos * 16.0) * 0.65 + mud_noise(mud_pos * 36.0) * 0.35 + (1.0 - low) * 0.25;
		float foam_mask = smoothstep(1.08 - foam * 0.42, 1.13 - foam * 0.42, foam_n);
		albedo = mix(albedo, vec3(0.99, 0.99, 1.0), foam_mask * 0.92);
		gloss *= 1.0 - foam_mask;
	}
	ALBEDO = albedo;
	METALLIC = 0.0;
	ROUGHNESS = mix(0.95, 0.25, clamp(gloss, 0.0, 1.0));
	SPECULAR = 0.5 * clamp(gloss, 0.0, 1.1);
	// The sky in the glass and a sheen along the paint's edges.
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = edge * edge;
	EMISSION = glow * (1.0 - mask * 0.8) + vec3(0.81, 0.9, 0.97) * (surface.y * (0.04 + 0.22 * fres) + surface.z * 0.14 * fres) * (1.0 - mask);
}
