// Small lamps on something that moves (a plane's, a fire engine's), all in one mesh: each vertex carries its lamp's
// number in its colour's alpha, and only the lamps that are lit are drawn (AirLamps).
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform int lit = 0;

void vertex() {
	int lamp = int(round(COLOR.a * 255.0));
	VERTEX *= float((lit >> lamp) & 1);
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
