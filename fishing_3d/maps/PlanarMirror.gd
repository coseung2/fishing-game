extends RefCounted
## The picture in the water: where the mirror camera stands, how large its
## picture is, and the camera the water reads it through (maps/Mirror.gdshaderinc).
## One place holds one (MapBase.water_picture); a place with its own picture size
## passes it to aim().
##
## In the game the picture is drawn on every other frame: between two drawings
## the mirror camera stays where it drew from and the water goes on reading it
## through that camera. It is drawn at once when there is no picture yet or
## the view has changed much since it.

## A picture is drawn on every `every`th frame. The game sets GAME (Lake); at 1
## it is left to be drawn each frame, as the place's viewport says, which is
## what tools and trials that stand a view and film it expect.
var every := 1:
	set(value):
		every = value
		if every <= 1: _release()
const GAME := 2
## Metres past the water at which what it mirrors is taken to stand, for a step
## taken between pictures (maps/Mirror.gdshaderinc). 0: endlessly far. A place
## sets its own with "mirror_reach" in its look (MapBase.make).
var reach := 0.0
## With frames between pictures, each is drawn this much wider than the view
## (in the tangent of the angle) and this much larger, so it is no coarser.
const WIDEN := 1.1
## Past these since the picture was drawn, the next one does not wait:
## radians turned (less where the view is narrow and the margin with it),
## metres moved, degrees of fov. MOVE is under a frame's walking, so that a
## walk is drawn every frame: what stands close by would shake otherwise. The
## frames between are saved standing and looking about.
const TURN := .035
const MOVE := .02
const ZOOM := 1.0

var _drawn := -1 # The process frame of the picture, -1: draw at the next aim.
var _from := Transform3D()
var _fov := 0.0
var _screen := Vector2.ZERO
var _material: Material
var _stilled: SubViewport # Drawn once at a time until _release().


## The next aim draws at once (back from a menu).
func due() -> void:
	_drawn = -1


## Stands `place.mirror` under the water as `cam` stands above it, and passes
## the water the camera that draws the picture. Does nothing while the last
## picture will still do: the camera and what the water was told only ever
## change together, with a new picture.
func aim(place, cam: Camera3D, resolution: Vector2i) -> void:
	var water: GeometryInstance3D = place.water as GeometryInstance3D
	var material: ShaderMaterial = water.material_override as ShaderMaterial if water != null else null
	var view: SubViewport = place.reflection
	var wide := WIDEN if every > 1 else 1.0
	var size := Vector2i((Vector2(resolution) * wide).round())
	if every > 1:
		var now := Engine.get_process_frames()
		var screen := cam.get_viewport().get_visible_rect().size
		var pose := cam.global_transform
		var turn := turn_limit(cam.fov)
		var keeps := _drawn >= 0 and now - _drawn < every \
			and view.size == size and screen == _screen and material == _material \
			and absf(cam.fov - _fov) <= ZOOM and pose.origin.distance_to(_from.origin) <= MOVE \
			and pose.basis.z.angle_to(_from.basis.z) <= turn and pose.basis.x.angle_to(_from.basis.x) <= turn
		if keeps: return
		_drawn = now
		_from = pose
		_fov = cam.fov
		_screen = screen
		_material = material
		# At the server, so that the viewport's own setting still says whether
		# this place's mirror draws at all (Lake stills it while travelling).
		if view.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			RenderingServer.viewport_set_update_mode(view.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ONCE)
			_stilled = view
	var mirror: Camera3D = place.mirror
	if view.size != size: view.size = size
	mirror.fov = cam.fov if wide == 1.0 else rad_to_deg(2.0 * atan(tan(deg_to_rad(cam.fov) * .5) * wide))
	var direction := (-cam.global_basis.z).bounce(Vector3.UP)
	var point := cam.global_position * Vector3(1, -1, 1)
	mirror.look_at_from_position(point, point + direction, Vector3.UP)
	if material == null: return
	# The camera as wide as the view; the water finds that in the wider picture.
	material.set_shader_parameter('mirror_vp', view_projection(mirror, cam.fov, size))
	material.set_shader_parameter('mirror_narrow', 1.0 / wide)
	material.set_shader_parameter('mirror_nearness', 1.0 / reach if reach > 0.0 else 0.0)
	material.set_shader_parameter('mirror_given', true)


## Gives the picture back to the viewport's own setting: drawn once, the server
## leaves it off, and at 1 nothing else would turn it on again.
func _release() -> void:
	if is_instance_valid(_stilled):
		var own := int(_stilled.render_target_update_mode) as RenderingServer.ViewportUpdateMode
		RenderingServer.viewport_set_update_mode(_stilled.get_viewport_rid(), own)
	_stilled = null
	_drawn = -1


## How far the view may turn before the next picture is due at once.
static func turn_limit(fov: float) -> float:
	var half := deg_to_rad(fov) * .5
	return minf(TURN, (atan(tan(half) * WIDEN) - half) * .8)


## The mirror camera's projection times its view, for a picture of this shape.
static func view_projection(mirror: Camera3D, fov: float, resolution: Vector2i) -> Projection:
	var lens := Projection.create_perspective(fov, float(resolution.x) / float(maxi(1, resolution.y)), mirror.near, mirror.far)
	return lens * Projection(mirror.global_transform.affine_inverse())


# The shader's sums (maps/Mirror.gdshaderinc), for the trial.

static func uv(vp: Projection, eye: Vector3, at: Vector3, flip: float, nearness := 0.0) -> Vector2:
	var on := eye + (at - eye) * (eye.y / (eye.y - at.y))
	var past := on * nearness + (on - eye * Vector3(1, -1, 1)).normalized()
	var c: Vector4 = vp * Vector4(past.x, past.y, past.z, nearness)
	return Vector2(.5, .5) + Vector2(.5, .5 * flip) * Vector2(c.x, c.y) / c.w


static func tex(at: Vector2, narrow: float) -> Vector2:
	return (at - Vector2(.5, .5)) * narrow + Vector2(.5, .5)


static func way_uv(vp: Projection, way: Vector3, flip: float) -> Vector2:
	var c: Vector4 = vp * Vector4(way.x, way.y, way.z, 0.0)
	return Vector2(.5, .5) + Vector2(.5, .5 * flip) * Vector2(c.x, c.y) / maxf(c.w, .12)
