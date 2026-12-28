// Starlight Fun Park's lights after dark, all drawn at once and added on top (the web game's src/render/parkNight.ts): the
// pools of light under the lamps and the washes of colour round the rides lie flat on the ground; the halos (the lamps',
// the bulbs' on their strings, the marquee lights round each ride) face the camera. Each is a square of a MultiMesh:
//   its colour; and its custom data: x its kind, y which ride it's for, z its place along the row of marquee lights.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

const float POOL = 0.0;
const float WASH = 1.0;
const float LAMP = 2.0;
const float BULB = 3.0;
const float MARQUEE = 4.0;
// The marquee: runs of this many lit bulbs chase round, as many dim ones between.
const float RUN = 3.0;

global uniform float evening;
// How bright the bulbs on the strings are (they twinkle a little, all together).
uniform float twinkle = 1.0;
// How strong each ride's wash is, and how far its marquee lights have gone round.
uniform float wash[12];
uniform float chase[12];

varying flat vec4 light;

void vertex() {
	float kind = INSTANCE_CUSTOM.x;
	int ride = int(INSTANCE_CUSTOM.y);
	light = vec4(COLOR.rgb, evening);
	if (kind < 0.5) {
		light.a *= 0.95;
	} else if (kind < 1.5) {
		light.a *= wash[ride];
	} else if (kind < 2.5) {
		light.a *= 0.75;
	} else if (kind < 3.5) {
		light.a *= twinkle;
	} else {
		light.rgb *= mod(floor(INSTANCE_CUSTOM.z - chase[ride]), RUN * 2.0) < RUN ? 1.0 : 0.22;
	}
	if (kind > 1.5) {
		// (The mesh lies flat: its z is the square's up.)
		float size = length(MODEL_MATRIX[0].xyz);
		vec3 middle = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
		POSITION = PROJECTION_MATRIX * vec4(middle + vec3(VERTEX.x, -VERTEX.z, 0.0) * size, 1.0);
	} else {
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	// A soft round glow, bright in the middle and fading to nothing at the edge.
	float out_ = length(UV - 0.5) * 2.0;
	float soft = out_ < 0.3 ? mix(1.0, 0.55, out_ / 0.3) : out_ < 0.65 ? mix(0.55, 0.16, (out_ - 0.3) / 0.35) : mix(0.16, 0.0, min(1.0, (out_ - 0.65) / 0.35));
	ALBEDO = light.rgb;
	ALPHA = min(1.0, soft * light.a);
}
