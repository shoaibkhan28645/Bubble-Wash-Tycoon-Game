// The hero seen through whatever stands in front of them (a building, a tree, a car): a glowing aqua shape drawn only
// where they're hidden, so the player always knows where they are (the web game's src/render/models/seeThrough.ts).
// Drawn over the hero's own meshes once everything solid is in, only where something is already nearer the camera (the
// depth test turned round). The hero, and what they carry, mark the pixels they show in (stencil 1, Kit.in_front):
// those are left alone, so arms and legs never show through the body; and each pixel takes the shape once.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, depth_test_inverted, skip_vertex_transform, shadows_disabled, fog_disabled;
stencil_mode read, write, compare_not_equal, 1;

// How much nearer the camera the shape is reckoned to be (metres): more than a pad or a kerb is high, so the ground the
// hero's feet stand in doesn't count as being in front.
const float PULL = 0.25;

void vertex() {
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX *= max(0.0, 1.0 - PULL / length(VERTEX));
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// A deep teal that stands out on light roofs and dark ones alike, lighter and more solid towards the edges.
	float rim = 1.0 - abs(normalize(NORMAL).z);
	ALBEDO = mix(vec3(0.09, 0.68, 0.74), vec3(0.75, 0.97, 1.0), rim * 0.4);
	ALPHA = 0.82 * (0.7 + 0.3 * rim);
}
