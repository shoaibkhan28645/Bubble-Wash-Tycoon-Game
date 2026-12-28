// How brightly a colour glows after dark: the bulbs' yellow (BULB in art/blender) and the haunted house's windows (SPOOK in
// art/blender/park.py). `night` lights them in the evening, and some in a storm too.
global uniform float night;
// How dark the evening is (0 by day, 1 at night): the signs.
global uniform float evening;
const vec3 BULB = vec3(1.0, 0.953, 0.627);
const vec3 SPOOK = vec3(0.722, 1.0, 0.416);

float bulb_glow(vec3 paint) {
	return (distance(paint, BULB) < 0.05 ? 2.6 : distance(paint, SPOOK) < 0.05 ? 1.4 : 0.0) * night;
}

// The light it gives off (`much` is in the web game's terms, light added to light; Godot takes it as a colour here).
vec3 shining(vec3 paint, float much) {
	return paint * pow(much, 1.0 / 2.2);
}
