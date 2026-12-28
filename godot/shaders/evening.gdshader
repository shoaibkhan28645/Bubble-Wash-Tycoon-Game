// The toy paint for Starlight Fun Park: after dark its bulbs light up (anything painted the bulb colour: the lamps, the
// rides' rims, the signs' edges), the haunted house's windows glow green, and the signs' boards shine (their vertices'
// colour is see-through: alpha 0). The web game's toyMaterial
// (src/render/models/build.ts).
shader_type spatial;
render_mode specular_disabled;

varying float glow;

#include "res://shaders/bulbs.gdshaderinc"

void vertex() {
	glow = bulb_glow(COLOR.rgb) + (COLOR.a < 0.5 ? 0.9 * evening : 0.0);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = shining(COLOR.rgb, glow);
	ROUGHNESS = 1.0;
}
