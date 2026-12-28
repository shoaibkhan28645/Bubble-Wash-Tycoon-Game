// A model with moving parts (a cow, a hen, a van) drawn in one go: every vertex belongs to one joint (its number is in
// the vertex colour's alpha) and is written where that joint is at rest, about the joint's own middle; `joints` says
// where each joint is now, three rows of a matrix each (JointedModel works them out).
// After dark the bulbs painted on it light up (see evening.gdshader).
shader_type spatial;
render_mode specular_disabled;

varying float glow;

#include "res://shaders/bulbs.gdshaderinc"

const int JOINTS = 18;
uniform vec4 joints[54];

void vertex() {
	int j = min(int(round(COLOR.a * 255.0)), JOINTS - 1) * 3;
	vec4 at = vec4(VERTEX, 1.0);
	VERTEX = vec3(dot(joints[j], at), dot(joints[j + 1], at), dot(joints[j + 2], at));
	glow = bulb_glow(COLOR.rgb);
	NORMAL = normalize(vec3(dot(joints[j].xyz, NORMAL), dot(joints[j + 1].xyz, NORMAL), dot(joints[j + 2].xyz, NORMAL)));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = shining(COLOR.rgb, glow);
	ROUGHNESS = 1.0;
}
