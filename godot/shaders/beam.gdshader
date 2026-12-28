// A searchlight's beam: bright at the lamp, fading out along it, added on top of the sky.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

global uniform float evening;
uniform float reach = 36.0;
varying float fade;

void vertex() {
	float along = VERTEX.y / reach;
	fade = 0.32 * (1.0 - along) * (1.0 - along);
}

void fragment() {
	ALBEDO = vec3(0.62, 0.74, 1.0) * fade;
	ALPHA = fade * evening;
}
