// An airliner, its parts moved as any jointed model's are, in its airline's two colours: the vertices painted in either
// carry its number over their joint's (64 a colour) and only their shade in their own colour (PlaneView).
#include "res://shaders/bulbs.gdshaderinc"
#include "res://shaders/joints.gdshaderinc"

uniform vec3 accent = vec3(1.0);
uniform vec3 accent2 = vec3(1.0);
#ifdef REVEALED
// Built this far: only what's further forward along her shows (metres, in her own space).
uniform float shown_from = -100.0;
varying float along;
#endif

varying vec3 paint;
varying float glow;

void vertex() {
	int code = int(round(COLOR.a * 255.0));
	int colour = code / 64;
	int joint = code - colour * 64;
	VERTEX = joint_point(joint, VERTEX);
	NORMAL = joint_normal(joint, NORMAL);
#ifdef REVEALED
	along = VERTEX.z;
#endif
	paint = COLOR.rgb * (colour == 1 ? accent : colour == 2 ? accent2 : vec3(1.0));
	glow = colour == 0 ? bulb_glow(COLOR.rgb) : 0.0;
}

void fragment() {
#ifdef REVEALED
	if (along < shown_from) {
		discard;
	}
#endif
	ALBEDO = paint;
	EMISSION = shining(paint, glow);
	ROUGHNESS = 1.0;
}
