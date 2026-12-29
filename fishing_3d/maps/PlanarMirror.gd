extends RefCounted
## The picture in the water: where the mirror camera stands, how large its
## picture is, and the camera the water reads it through (maps/Mirror.gdshaderinc).
## One place holds one (MapBase.water_picture); a place with its own picture size
## passes it to aim().


## Stands `place.mirror` under the water as `cam` stands above it, and passes
## the water the camera that draws the picture.
func aim(place, cam: Camera3D, resolution: Vector2i) -> void:
	var mirror: Camera3D = place.mirror
	if place.reflection.size != resolution: place.reflection.size = resolution
	mirror.fov = cam.fov
	var direction := (-cam.global_basis.z).bounce(Vector3.UP)
	var point := cam.global_position * Vector3(1, -1, 1)
	mirror.look_at_from_position(point, point + direction, Vector3.UP)
	var water: GeometryInstance3D = place.water as GeometryInstance3D
	if water == null: return
	var material := water.material_override as ShaderMaterial
	if material == null: return
	material.set_shader_parameter('mirror_vp', view_projection(mirror, cam.fov, resolution))
	material.set_shader_parameter('mirror_given', true)


## The mirror camera's projection times its view, for a picture of this shape.
static func view_projection(mirror: Camera3D, fov: float, resolution: Vector2i) -> Projection:
	var lens := Projection.create_perspective(fov, float(resolution.x) / float(maxi(1, resolution.y)), mirror.near, mirror.far)
	return lens * Projection(mirror.global_transform.affine_inverse())


# The shader's sums (maps/Mirror.gdshaderinc), for the trial.

static func uv(vp: Projection, eye: Vector3, at: Vector3, flip: float) -> Vector2:
	var on := eye + (at - eye) * (eye.y / (eye.y - at.y))
	var c: Vector4 = vp * Vector4(on.x, on.y, on.z, 1.0)
	return Vector2(.5, .5) + Vector2(.5, .5 * flip) * Vector2(c.x, c.y) / c.w


static func way_uv(vp: Projection, way: Vector3, flip: float) -> Vector2:
	var c: Vector4 = vp * Vector4(way.x, way.y, way.z, 0.0)
	return Vector2(.5, .5) + Vector2(.5, .5 * flip) * Vector2(c.x, c.y) / maxf(c.w, .12)
