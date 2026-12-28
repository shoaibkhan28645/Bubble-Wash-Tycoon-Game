// The joints of a model with moving parts (JointedModel): every vertex belongs to one (its number is in the vertex
// colour's alpha) and is written where that joint is at rest, about the joint's own middle; `joints` says where each
// joint is now, three rows of a matrix each.
const int JOINTS = 18;
uniform vec4 joints[54];

vec3 joint_point(int joint, vec3 at) {
	int j = min(joint, JOINTS - 1) * 3;
	return vec3(dot(joints[j], vec4(at, 1.0)), dot(joints[j + 1], vec4(at, 1.0)), dot(joints[j + 2], vec4(at, 1.0)));
}

vec3 joint_normal(int joint, vec3 normal) {
	int j = min(joint, JOINTS - 1) * 3;
	return normalize(vec3(dot(joints[j].xyz, normal), dot(joints[j + 1].xyz, normal), dot(joints[j + 2].xyz, normal)));
}
