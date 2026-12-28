// A model with moving parts (a cow, a hen, a van) drawn in one go: its joints are moved here (joints.gdshaderinc;
// JointedModel works out where each one is).
// After dark the bulbs painted on it light up (see evening.gdshader).
shader_type spatial;
render_mode specular_disabled;

varying float glow;

#include "res://shaders/bulbs.gdshaderinc"
#include "res://shaders/joints.gdshaderinc"

void vertex() {
	int joint = int(round(COLOR.a * 255.0));
	VERTEX = joint_point(joint, VERTEX);
	NORMAL = joint_normal(joint, NORMAL);
	glow = bulb_glow(COLOR.rgb);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = shining(COLOR.rgb, glow);
	ROUGHNESS = 1.0;
}
