extends RefCounted
## Radius and height in millimetres. The line tie and water datum are at zero.
const PROFILE := [
	[0,-103], [9,-101], [12,-94], [12,-79], [9,-76], [10,-58],
	[22,-47], [39,-23], [47,-3], [48,5], [48,11], [46,23],
	[40,36], [26,53], [16,64], [14,72], [14,94], [14,114],
	[14,138], [14,157], [16,160], [16,193], [13,200], [0,203]
]
const SIDES := 56
const STEPS := 5
const BLACK := Color('1b1f23')
const BAND := Color('c0954f')
const RED := Color('ff4614')
const PALE := Color('fff6bd')

## The paint at a height (mm): black below, the bright half above the water
## line, and rings between.
static func paint(at: float) -> Color:
	for ring in [[-79, -76, BAND], [-3, 5, BAND], [64, 72, BAND], [94, 114, PALE], [157, 160, PALE], [5, 64, RED], [114, 138, RED], [160, 204, RED]]:
		if at >= ring[0] and at < ring[1]: return ring[2]
	return BLACK

static func build() -> MeshInstance3D:
	# The turned shape, its corners eased, every change of paint on a ring of its own.
	var line := []
	for i in PROFILE.size() - 1:
		var p := []
		for k in [i - 1, i, i + 1, i + 2]:
			var at: Array = PROFILE[clampi(k, 0, PROFILE.size() - 1)]
			p.append(Vector2(at[0], at[1]))
		for k in STEPS:
			var t := k / float(STEPS)
			var eased: Vector2 = p[1].cubic_interpolate_in_time(p[2], p[0], p[3], t, p[1].distance_to(p[2]), -maxf(.01, p[0].distance_to(p[1])), p[1].distance_to(p[2]) + maxf(.01, p[2].distance_to(p[3])))
			line.append(Vector2(maxf(0.0, eased.x), eased.y))
	line.append(Vector2(0, PROFILE[-1][1]))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in line.size() - 1:
		var a: Vector2 = line[i] * .001
		var b: Vector2 = line[i + 1] * .001
		var colour := paint((line[i].y + line[i + 1].y) * .5)
		var lean := []
		for k in [i, i + 1]:
			var way: Vector2 = line[mini(k + 1, line.size() - 1)] - line[maxi(k - 1, 0)]
			lean.append(Vector2(way.y, -way.x).normalized())
		for j in SIDES:
			for corner in [0, 1, 2, 2, 1, 3]:
				var angle: float = TAU * (j + int(corner) % 2) / SIDES
				var radial := Vector3(cos(angle), 0, sin(angle))
				var point := a if corner < 2 else b
				var normal: Vector2 = lean[0 if corner < 2 else 1]
				st.set_color(colour)
				st.set_normal((radial * normal.x + Vector3.UP * normal.y).normalized())
				st.add_vertex(radial * point.x + Vector3.UP * point.y)
	st.index()
	var mat := ShaderMaterial.new()
	mat.shader = preload('res://assets/StrikeFloat.gdshader')
	var result := MeshInstance3D.new()
	result.name = 'StrikeFloat'
	result.mesh = st.commit()
	result.material_override = mat
	return result
