// Rest space is measured on the species' body, not on the flying wing span.
// The carpal edge wraps down the flank; the trailing vanes go back and up
// over it. Narrow outer primaries meet over the tail on separate layers.
void closed_wing(float s, float chord, float surface, float side,
		float front_z, float end_z, float wide, float deep, float rump_y, float cover,
		out vec3 p, out vec3 n) {
	s = clamp(s, 0.0, 1.0);
	chord = clamp(chord, 0.0, 1.0);
	float outer = smoothstep(.45, .98, s);
	float tip = smoothstep(.58, 1.0, s);
	float vane = 1.0 - smoothstep(.45, 1.0, s);
	// The chord still occupies length: no coincident primary triangles.
	float z = mix(front_z, end_z, s) + (end_z - front_z) *
			(.12 + .20 * sin(PI * s)) * (1.0 - .90*s) * chord;
	float t = clamp((z - front_z) / (end_z - front_z), 0.0, 1.0);
	float profile = 1.0 - smoothstep(.22, .78, t);
	float a = mix(-.67, mix(1.17, 1.61, cover), chord);
	float thick = .043 * sin(PI * chord) * vane * surface;
	float radial = (.32 + .73*profile + thick) * (1.0 - .52*tip);
	// Shoulder at the scapula; the two coverts arch out around the breast.
	float shoulder = smoothstep(.0, .16, s);
	float x = wide * radial * cos(a) * mix(.69, 1.0, shoulder);
	float root_y = radial*sin(a)*mix(1.0,mix(.80,1.0,shoulder),cover);
	float y = deep * (root_y + .30*(1.0-shoulder)*(1.0-cover)) + rump_y*t;
	// Almost straight primaries cross narrowly, instead of forming two rails.
	float layered = side > 0.0 ? .075 + .075*cover : 0.0;
	// In a gull the primaries overlap as a single broad tapered hand. The
	// outside feathers end a little before the center ones, rounding off
	// the rear instead of tracing two skinny parallel lines.
	float rear = smoothstep(.73, 1.0, s);
	z -= cover * (end_z-front_z) * .045 * rear * (1.0-chord);
	float narrow = .31 - .52*tip + .17*(.5-chord);
	float broad = .28 - .47*tip + .67*(.5-chord);
	x = mix(x, wide * mix(narrow,broad,cover), outer);
	y = mix(y, rump_y - cover*.10*deep + deep*(.15 + layered + .14*(chord-.5) + .015*surface), outer);
	p = vec3(side*x, y, z);
	n = normalize(mix(vec3(side*cos(a), sin(a), .12*sin(PI*t)),
			vec3(side*.14, 1.0, .08), outer)) * surface;
}

// A resting bird carries its breast higher, but the supported feet must stay
// where habitat put them. Call only on plumage/head, not on the legs.
void rest_chest(inout vec3 p, inout vec3 n, float hinge_z, float amount, float lift) {
	float a = lift*amount;
	mat2 rise = mat2(vec2(cos(a),sin(a)), vec2(-sin(a),cos(a)));
	p.yz = vec2(0.0,hinge_z) + rise*(p.yz - vec2(0.0,hinge_z));
	n.yz = rise*n.yz;
}
