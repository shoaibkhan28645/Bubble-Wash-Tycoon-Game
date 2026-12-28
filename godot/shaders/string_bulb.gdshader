// The coloured bulbs on their strings: paint by day, lit after dark.
shader_type spatial;
render_mode unshaded, shadows_disabled;

global uniform float evening;

void fragment() {
	// (As the web game has it, light times light; a colour here.)
	ALBEDO = COLOR.rgb * pow(0.62 + 0.9 * evening, 1.0 / 2.2);
}
