extends RefCounted
## Three opaque mesh surfaces live under the existing backdrop, not in the fish list.
## Shade in tank-local coordinates so the stage has depth, not a screen-space overlay.
const AQUARIUM_LAYER := 19
const DISPLAY_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform int part = 0;
varying vec3 tank_point;
varying vec4 tint;

void vertex() {
	tank_point = VERTEX;
	tint = COLOR;
}

float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

// Small drifting flecks behind the fish, not over the camera or the type.
float drift(vec2 p, float t) {
	p = p * vec2(19.0, 24.0) + vec2(t * 0.11, -t * 0.14);
	vec2 cell = floor(p);
	float h = hash2(cell);
	vec2 f = fract(p) - vec2(0.24 + h * 0.50, 0.28 + hash2(cell + 72.3) * 0.46);
	float speck = 1.0 - smoothstep(0.043, 0.17, length(f * vec2(1.0, 1.25)));
	return step(0.93, h) * speck * h;
}

// Narrow branching highlights, broken into softer islands instead of parallel bars.
float caustic(vec2 p, float t) {
	vec2 q = p * 6.3;
	float a = sin(q.x * 0.81 + q.y * 0.63 + sin(q.y * 1.17 - t * 0.82) * 0.97 + t * 0.47);
	float b = sin(q.y * 1.13 - q.x * 0.47 + sin(q.x * 0.68 - t * 0.76) * 1.19 - t * 0.61);
	float line = 1.0 - smoothstep(0.04, 0.30, abs(a + b * 0.71));
	float broken = smoothstep(-0.46, 0.8, sin(p.x * 1.44 - p.y * 1.78 + t * 0.51) + 0.26 * b);
	return line * broken;
}

vec3 water_column(vec2 p, float t) {
	float x = p.x - 0.62 + (2.02 - p.y) * 0.34;
	float lens = 1.0 - smoothstep(0.02, 1.0, length(vec2(
		x / 3.38, (p.y - 1.32) / 3.26)));
	float beam = sin(x * 6.28 + p.y * 1.81 + sin(x * 2.31 + t * 0.43) * 1.32);
	float scatter = lens * (0.96 + 0.033 * beam);
	float deep = smoothstep(-1.43, 1.96, p.y);
	vec3 c = mix(vec3(0.048, 0.097, 0.164), vec3(0.065, 0.134, 0.221), deep);
	c += vec3(0.100, 0.212, 0.190) * scatter;
	c += vec3(0.024, 0.034, 0.019) * scatter * smoothstep(-0.07, 1.9, p.y);
	return c;
}

void fragment() {
	vec3 p = tank_point;
	if (part == 0) { p.z -= 1.936; }
	float t = TIME * 0.74;
	vec3 c;
	if (part == 0) {
		c = water_column(p.xy, t);
		c += vec3(0.027, 0.042, 0.038) * drift(p.xy, t) *
			(0.22 + 0.52 * smoothstep(-1.20, 0.61, p.y));

		// Light breaks on the upper surface; the swimmer's space stays calm.
		float edge = 2.02 + 0.036 * sin(p.x * 2.33 + t * 0.44)
			+ 0.017 * sin(p.x * 6.83 - t * 0.87);
		float top = smoothstep(edge - 0.31, edge, p.y);
		float strands = caustic(p.xy * vec2(0.76, 2.23), t);
		c += vec3(0.042, 0.074, 0.070) * top * (0.25 + 0.75 * strands) *
			(0.25 + 0.75 * (1.0 - smoothstep(0.3, 3.55, abs(p.x - 0.38))));
	} else if (part == 1) {
		float warmth = 1.0 - smoothstep(0.1, 3.3, length(vec2(p.x - 0.22, (p.z + 0.10) * 0.64)));
		float pebbles = hash2(floor(p.xz * vec2(104.0, 120.0)));
		float grit = (pebbles - 0.5) * (0.019 + 0.017 * warmth);
		float drift_line = sin(p.x * 2.6 + p.z * 3.9 + sin(p.z * 5.1) * 0.38) * 0.5 + 0.5;
		c = mix(vec3(0.047, 0.090, 0.121), vec3(0.143, 0.176, 0.153), warmth);
		c += grit + vec3(0.017, 0.020, 0.008) * drift_line * warmth;
		float center_lit = smoothstep(-1.39, 0.30, p.x);
		c += vec3(0.083, 0.122, 0.093) * caustic(p.xz, t) * (0.08 + warmth * 0.72) * center_lit;
		// The rear sand shelf blends into the same water column it touches.
		float far = 1.0 - smoothstep(-1.91, -0.58, p.z);
		c = mix(c, water_column(p.xy, t), far);
	} else {
		float distant = 1.0 - smoothstep(-1.62, -0.53, p.z);
		c = mix(tint.rgb, water_column(p.xy, t), distant * 0.25);
		float rock = step(0.5, tint.a);
		float sediment = sin((p.y + p.x * 0.21 + sin(p.z * 11.0 + p.x) * 0.027) * 77.0);
		float sanded = hash2(floor((p.xz + p.y * vec2(.62,.86)) * 128.0)) - 0.5;
		c += rock * (sanded * 0.027 + sediment * 0.008);
		c += vec3(0.024, 0.044, 0.033) * caustic(p.xz + vec2(0.0, p.y * 0.48), t) *
			smoothstep(-1.42, -0.38, p.y);
	}
	// At a grazing angle the viewing glass mixes in the gentle cyan side spill.
	float pane = smoothstep(0.37, 0.77, abs(p.x) / max(0.5, 3.6 - p.z));
	vec3 glass = mix(vec3(0.085, 0.213, 0.305), vec3(0.115, 0.244, 0.333),
		smoothstep(-1.54, 1.72, p.y));
	c = mix(c, glass, pane * 0.90);
	ALBEDO = OUTPUT_IS_SRGB ? c : mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)),
		step(vec3(0.04045), c));
}
"""

static func install(backdrop: MeshInstance3D, lake_camera: Camera3D) -> void:
	var shader := Shader.new()
	shader.code = DISPLAY_SHADER
	# The original wall stays on its original layer, even in the offscreen lake world.
	# Only these three surfaces are specific to the aquarium camera.
	lake_camera.set_cull_mask_value(AQUARIUM_LAYER, false)
	_add_surface(backdrop, &"WaterColumn", _backplate(), _material(shader, 0), Vector3(0,0,.064))
	_add_surface(backdrop, &"SandBed", _sand_bed(), _material(shader, 1), -backdrop.position)
	_add_surface(backdrop, &"BankSilhouettes", _bank(), _material(shader, 2), -backdrop.position)

static func _material(shader: Shader, part: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter(&"part", part)
	return material

static func _add_surface(backdrop: MeshInstance3D, label: StringName, mesh: ArrayMesh, material: ShaderMaterial, offset: Vector3) -> void:
	var surface := MeshInstance3D.new()
	surface.name = label
	surface.mesh = mesh
	surface.material_override = material
	surface.position = offset
	surface.layers = 1 << (AQUARIUM_LAYER - 1)
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	backdrop.add_child(surface)

static func _backplate() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(-10,-6,0)
	var b := Vector3(10,-6,0)
	var c := Vector3(10,6,0)
	var d := Vector3(-10,6,0)
	_triangle(tool, a, b, c, Color.WHITE)
	_triangle(tool, a, c, d, Color.WHITE)
	tool.index()
	return tool.commit()

static func _sand_y(x: float, z: float) -> float:
	return -1.35 - 0.117 * (z + 1.91) + 0.052 * sin(x * 1.11 + z * 1.78) + 0.031 * cos(x * 2.37 - z)

static func _sand_bed() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(9):
		for i in range(18):
			var x := -5.70 + float(i) * 0.634
			var z := -1.942 + float(j) * 0.441
			var nx := x + 0.634
			var nz := z + 0.441
			var a := Vector3(x, _sand_y(x,z), z)
			var b := Vector3(nx, _sand_y(nx,z), z)
			var c := Vector3(nx, _sand_y(nx,nz), nz)
			var d := Vector3(x, _sand_y(x,nz), nz)
			_triangle(tool, a, b, c, Color.WHITE)
			_triangle(tool, a, c, d, Color.WHITE)
	tool.index()
	return tool.commit()

static func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	tool.set_color(color)
	tool.add_vertex(a)
	tool.add_vertex(b)
	tool.add_vertex(c)

static func _variation(seed: float) -> float:
	# No engine random state: decorative geometry cannot change bites or loot.
	return fposmod(sin(seed * 35.181 + 17.991) * 8157.813, 1.0)

static func _bank() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Weight the low corners asymmetrically while keeping the center and fish silhouettes clear.
	_slate(tool, -2.66, -1.43, Vector3(.58,.32,.25), -.31, 11.)
	_slate(tool, -2.52, -1.20, Vector3(.38,.12,.18), .52, 16.)
	_slate(tool, -2.72, -.22, Vector3(.51,.24,.38), .19, 21.)
	_slate(tool, -2.19, -1.34, Vector3(.26,.12,.18), -.81, 2.)
	_slate(tool, 2.31, -1.41, Vector3(.42,.23,.26), -.52, 31.)
	_slate(tool, 2.71, -.68, Vector3(.69,.29,.33), .32, 41.)
	_slate(tool, 3.12, -.31, Vector3(.42,.19,.30), -.38, 48.)
	_slate(tool, 1.36, -1.38, Vector3(.15,.055,.095), .46, 7.)
	_slate(tool, -.42, -1.19, Vector3(.13,.047,.09), -.46, 18.)
	_grass(tool, -2.81, -1.72, 1.83, 8, 7.)
	_grass(tool, -3.24, -1.39, 1.46, 6, 13.)
	_grass(tool, -2.12, -1.72, .68, 5, 23.)
	_grass(tool, 2.80, -1.64, 1.21, 7, 33.)
	_grass(tool, 2.49, -1.69, .74, 6, 47.)
	_grass(tool, 2.75, -.35, .66, 5, 57.)
	_grass(tool, -2.77, -.03, .34, 4, 71.)
	tool.index()
	return tool.commit()

static func _slate(tool: SurfaceTool, x: float, z: float, ext: Vector3, tilt: float, salt: float) -> void:
	var root := Vector3(x, _sand_y(x,z)-.022, z)
	var lower := PackedVector3Array()
	var shoulder := PackedVector3Array()
	var crown := PackedVector3Array()
	for i in range(7):
		var a := TAU * float(i) / 7.0 + tilt
		var r := 0.70 + _variation(salt + i*.83) * .30
		var d := Vector3(cos(a)*ext.x*r, 0.0, sin(a)*ext.z*r)
		lower.append(root + d*.75)
		shoulder.append(root + d + Vector3.UP*ext.y*(.30+.17*_variation(salt+i)))
		crown.append(root + d*.60 + Vector3.UP*ext.y*(.79+.17*_variation(salt+3.+i)-d.x*.26))
	var pivot := root + Vector3(ext.x*.15, ext.y*.89, -ext.z*.16)
	for i in range(7):
		var j := (i+1)%7
		var facing := 0.45 + 0.55*maxf(0., sin(float(i)*TAU/7.0 + tilt))
		var shade := Color(.052,.079,.081).lerp(Color(.095,.134,.131), facing)
		var top := Color(.114,.157,.157).lerp(Color(.173,.210,.185), _variation(salt+float(i)*.29))
		_triangle(tool, lower[i], lower[j], shoulder[j], shade.darkened(.24))
		_triangle(tool, lower[i], shoulder[j], shoulder[i], shade.darkened(.24))
		_triangle(tool, shoulder[i], shoulder[j], crown[j], shade)
		_triangle(tool, shoulder[i], crown[j], crown[i], shade)
		_triangle(tool, crown[i], crown[j], pivot, top)

static func _grass(tool: SurfaceTool, x: float, z: float, height: float, count: int, salt: float) -> void:
	for i in range(count):
		var s := salt + float(i) * 1.718
		var px := x + lerpf(-.23,.23,_variation(s))
		var pz := z + lerpf(-.05,.12,_variation(s+1.))
		var base := Vector3(px, _sand_y(px,pz)-.022, pz)
		var h := height * lerpf(.55,1.0,_variation(s+2.))
		var lean := lerpf(-.53,.58,_variation(s+3.))
		var width := lerpf(.022,.057,_variation(s+4.)) * minf(1.0, .59+h*.71)
		var side := Vector3(cos(s), 0., sin(s))
		_blade(tool, base, h, lean, width, side, s)

static func _blade_color(salt: float, t: float) -> Color:
	var face := Color(.046,.105,.105).lerp(Color(.141,.264,.184), smoothstep(.12,.92,t))
	face = face.lerp(Color(.157,.213,.121), _variation(salt+3.6)*.37)
	face.a = 0.0
	return face

static func _vertex(tool: SurfaceTool, p: Vector3, c: Color) -> void:
	tool.set_color(c)
	tool.add_vertex(p)

static func _blade(tool: SurfaceTool, base: Vector3, h: float, lean: float, width: float, side: Vector3, salt: float) -> void:
	const STEPS := 11
	var old_left := base
	var old_right := base
	var old_ridge := base
	var old_color := _blade_color(salt, 0.0)
	for i in range(1,STEPS+1):
		var t := float(i) / float(STEPS)
		var sway := sin(t*1.84) * lean * pow(t,1.23) + .19 * sin(3.94*t) * t * cos(salt)
		var center := base + Vector3(sway, h*t, .18*sin(t*2.71)*t)
		var blade_width := width * pow(maxf(0.,sin(t*PI)), .81) * (1.10 - t*.43)
		var turn := side.rotated(Vector3.UP, t*1.06 + .18*sin(salt))
		var left := center - turn*blade_width
		var right := center + turn*blade_width
		var ridge := center + Vector3.BACK*blade_width*.26
		var face := _blade_color(salt, t)
		if i>1:
			_vertex(tool, old_left, old_color.darkened(.17))
			_vertex(tool, old_ridge, old_color)
			_vertex(tool, ridge, face)
			_vertex(tool, old_ridge, old_color)
			_vertex(tool, old_right, old_color.lightened(.10))
			_vertex(tool, ridge, face)
		if i<STEPS:
			_vertex(tool, old_left, old_color.darkened(.17))
			_vertex(tool, ridge, face)
			_vertex(tool, left, face.darkened(.17))
			_vertex(tool, old_right, old_color.lightened(.10))
			_vertex(tool, right, face.lightened(.10))
			_vertex(tool, ridge, face)
		old_left = left
		old_right = right
		old_ridge = ridge
		old_color = face
