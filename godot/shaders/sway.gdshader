// A breeze through the fields (the web game's src/render/wind.ts): the plants sway, the more the higher they stand
// above the ground, in gusts that roll across the map (worked out where each vertex is in the world).
shader_type spatial;
render_mode specular_disabled, world_vertex_coords;

// Metres of sway per metre of height, squared: about 0.05 for crops a metre high, less for trees.
uniform float strength = 0.03;
// Ground level the sway is measured from (crop beds stand a little above 0).
const float ROOT = 0.1;

void vertex() {
	float height = max(0.0, VERTEX.y - ROOT);
	float gust = sin(TIME * 1.6 + VERTEX.x * 0.45 + VERTEX.z * 0.3) + 0.45 * sin(TIME * 2.7 + VERTEX.x * 1.3 - VERTEX.z * 0.7);
	VERTEX.xz += vec2(1.0, 0.35) * gust * strength * height * height;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
