extends RefCounted
## Locally authored, single-surface low-floor decor. No textures, imports, physics
## shapes, random game state or new lighting. The same meshes drive the previews.

const UNDERWATER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
varying vec3 pigment;
varying vec3 local_pos;
void vertex() {
	pigment = COLOR.rgb;
	local_pos = VERTEX;
}
void fragment() {
	vec3 p = local_pos;
	float a = sin(p.x*31.0 + p.z*24.0 + 0.75*sin(p.z*19.0 + TIME*.32));
	float b = sin(p.z*28.0 - p.x*16.0 + TIME*.51);
	float vein = 1.0 - smoothstep(0.09, 0.26, abs(a + b*.59));
	float height = smoothstep(0.0,.29,p.y);
	vec3 c = pigment * mix(0.75,1.04,height) + vec3(.021,.055,.047)*vein*(.32+.57*height);
	ALBEDO = OUTPUT_IS_SRGB ? c : mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)),
		step(vec3(0.04045), c));
}
"""


static func material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = UNDERWATER
	var result := ShaderMaterial.new()
	result.shader = shader
	return result


static func build(kind: String) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"plant": _plant(tool)
		"stone": _stones(tool)
		"wood": _wood(tool)
		_: return null
	return tool.commit()


static func _salt(n: float) -> float:
	return fposmod(sin(n * 37.219 + 11.37) * 13627.179, 1.0)


static func _point(t: SurfaceTool, p: Vector3, shade: Color) -> void:
	t.set_color(shade)
	t.add_vertex(p)


static func _tri(t: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, shade: Color) -> void:
	_point(t, a, shade)
	_point(t, b, shade)
	_point(t, c, shade)


static func _facet(t: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, shade: Color) -> void:
	_tri(t, a, b, c, shade)
	_tri(t, a, c, d, shade.darkened(.055))


static func _cobble(t: SurfaceTool, center: Vector3, size: Vector3, spin: float, salt: float,
		low: Color, high: Color) -> void:
	var rings := [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for i in range(8):
		var h := float(i)
		var a := h * TAU / 8.0 + spin
		var rel := Vector3(cos(a)*size.x,0,sin(a)*size.z) * lerpf(.75,1.0,_salt(salt+h))
		rings[0].append(center + rel*.76)
		rings[1].append(center + rel + Vector3.UP*size.y*lerpf(.44,.57,_salt(h+salt*1.09)))
		rings[2].append(center + rel*.61 + Vector3.UP*size.y*lerpf(.84,.98,_salt(h+salt*1.19)))
	var peak := center + Vector3(size.x*.11, size.y, -size.z*.19)
	for i in range(8):
		var j := (i+1)%8
		var grad := _salt(float(i)*1.16+salt)
		var face := low.lerp(high, grad*.43)
		var cap := low.lerp(high, .50+grad*.49)
		_facet(t, rings[0][i],rings[0][j],rings[1][j],rings[1][i],face)
		_facet(t, rings[1][i],rings[1][j],rings[2][j],rings[2][i],face.lerp(cap,.48))
		_tri(t, rings[2][i],rings[2][j],peak,cap)


static func _stones(t: SurfaceTool) -> void:
	_cobble(t, Vector3(-.035,-.018,-.027), Vector3(.128,.151,.092), .42, 11.9,
		Color("#56676d"), Color("#bbc6b1"))
	_cobble(t, Vector3(.069,-.010,.067), Vector3(.081,.090,.071), -.68, 17.0,
		Color("#465b63"), Color("#8ca1a6"))
	_cobble(t, Vector3(.085,-.015,-.075), Vector3(.053,.054,.057), 1.24, 22.1,
		Color("#81785d"), Color("#c1ab82"))
	_cobble(t, Vector3(-.096,-.010,.083), Vector3(.044,.047,.040), -.26, 9.0,
		Color("#685d46"), Color("#99876e"))


static func _plant(t: SurfaceTool) -> void:
	_cobble(t, Vector3(.014,-.018,.005), Vector3(.063,.043,.056), .1, 14.9,
		Color("#384f42"), Color("#657652"))
	const LEAF_STEPS := 8
	for i in range(12):
		var k := float(i)
		var a := 2.39996323 * k
		var axis := Vector3(cos(a),0,sin(a))
		var side := Vector3(-axis.z,0,axis.x)
		var base := axis*lerpf(.006,.026,_salt(k+3.7))
		var tall := lerpf(.135,.282,_salt(k+12.8))
		var lean := lerpf(.061,.119,_salt(k+5.6))
		var width := lerpf(.019,.037,_salt(k+19.6))
		var shade0 := Color("#244f44").lerp(Color("#34644a"), _salt(k+10.3))
		var shade1 := Color("#73a35f").lerp(Color("#a2b76a"), _salt(k+23.9))
		var last_l := base
		var last_r := base
		var last_m := base
		for step in range(1, LEAF_STEPS+1):
			var u := float(step)/LEAF_STEPS
			var v := sin(u*PI)
			var spine := base + Vector3.UP*tall*(1.05*u-.065*pow(u,4)) + axis*lean*u*u + side*sin(u*4.4+k)*.014*u
			var side_now := side.rotated(Vector3.UP,.57*u)
			var radius := width*pow(maxf(0.0,v),.83) * (1.13-.33*u)
			var left := spine-side_now*radius-Vector3.UP*radius*.12
			var right := spine+side_now*radius-Vector3.UP*radius*.30
			var color := shade0.lerp(shade1,pow(u,.82))
			if step > 1:
				_tri(t,last_l,last_m,left,color.darkened(.18))
				_tri(t,last_m,last_r,right,color.darkened(.09))
			if step < LEAF_STEPS:
				_tri(t,last_m,spine,left,color)
				_tri(t,last_m,right,spine,color.lightened(.09))
			last_l = left
			last_r = right
			last_m = spine


static func _tube(t: SurfaceTool, path: PackedVector3Array, radius: PackedFloat32Array, seed: float) -> void:
	const SIDES := 7
	var old := PackedVector3Array()
	for i in range(path.size()):
		var at := path[i]
		var tangent := (path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var up := Vector3.UP if absf(tangent.dot(Vector3.UP)) < .94 else Vector3.BACK
		var axis := tangent.cross(up).normalized()
		var side := tangent.cross(axis).normalized()
		var ring := PackedVector3Array()
		for j in range(SIDES):
			var s := float(j)
			var a := s*TAU/SIDES+float(i)*.12
			var width := radius[i]*lerpf(.73,1.14,_salt(s+seed+.11*float(i)))
			ring.append(at+(axis*cos(a)+side*sin(a))*width)
		for j in range(SIDES):
			var n := (j+1)%SIDES
			var grain := _salt(float(j)*.79+seed)
			var color := Color("#463b31").lerp(Color("#a17d5a"),.19+grain*.72)
			if i > 0:
				_facet(t,old[j],old[n],ring[n],ring[j],color)
			if i == 0 or i == path.size()-1:
				var cut := Color("#928069").lerp(Color("#c6a476"),.20+.34*grain)
				_tri(t,ring[j],ring[n],at,cut)
		old = ring


static func _wood(t: SurfaceTool) -> void:
	_tube(t, PackedVector3Array([Vector3(-.128,.020,.001),Vector3(-.067,.039,-.016),
		Vector3(.052,.053,-.038),Vector3(.171,.064,-.013),Vector3(.285,.066,.014),
		Vector3(.396,.082,.026),Vector3(.493,.091,.047)]),
		PackedFloat32Array([.033,.051,.067,.063,.054,.035,.018]), 13.2)
	_tube(t, PackedVector3Array([Vector3(.055,.051,-.024),Vector3(.097,.083,-.079),
		Vector3(.112,.127,-.110),Vector3(.134,.170,-.132),Vector3(.168,.217,-.128)]),
		PackedFloat32Array([.031,.030,.023,.011,.005]), 17.1)
	_tube(t, PackedVector3Array([Vector3(.202,.048,-.001),Vector3(.246,.077,.060),
		Vector3(.283,.092,.091),Vector3(.351,.119,.123)]),
		PackedFloat32Array([.035,.028,.019,.004]), 23.3)
	_tube(t, PackedVector3Array([Vector3(.316,.057,.026),Vector3(.341,.091,-.020),
		Vector3(.376,.130,-.054),Vector3(.423,.162,-.065)]),
		PackedFloat32Array([.028,.021,.013,.004]), 29.6)
