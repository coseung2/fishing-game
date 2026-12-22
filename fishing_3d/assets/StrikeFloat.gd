extends RefCounted
## Radius and height in millimetres. The line tie and water datum are at zero.
const PROFILE := [
	[0,-103], [9,-101], [12,-94], [12,-79], [9,-76], [10,-58],
	[22,-47], [39,-23], [47,-3], [48,5], [48,11], [46,23],
	[40,36], [26,53], [16,64], [14,72], [14,94], [14,114],
	[14,138], [14,157], [16,160], [16,193], [13,200], [0,203]
]
const SIDES := 24

static func build() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in PROFILE.size()-1:
		var a := Vector2(PROFILE[i][0], PROFILE[i][1]) * .001
		var b := Vector2(PROFILE[i+1][0], PROFILE[i+1][1]) * .001
		var normal := Vector2(b.y-a.y, a.x-b.x).normalized()
		var colour := Color('21252a')
		if i in [3,8,14]: colour = Color('b68b4c')
		if i in [9,10,11,12,13,17,20,21,22]: colour = Color('ff4614')
		if i in [16,19]: colour = Color('fff6bd')
		for j in SIDES:
			for corner in ([2,1,3] if a.x == 0 else [0,1,2] if b.x == 0 else [0,1,2,2,1,3]):
				var angle: float = TAU * (j + int(corner)%2) / SIDES
				var radial := Vector3(cos(angle),0,sin(angle))
				var point := a if corner < 2 else b
				st.set_color(colour)
				st.set_normal(radial*normal.x + Vector3.UP*normal.y)
				st.add_vertex(radial*point.x + Vector3.UP*point.y)
	st.index()
	var mat := ShaderMaterial.new()
	mat.shader = preload('res://assets/StrikeFloat.gdshader')
	var result := MeshInstance3D.new()
	result.name = 'StrikeFloat'
	result.mesh = st.commit()
	result.material_override = mat
	return result
