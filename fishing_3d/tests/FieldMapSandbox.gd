extends Node
## Test-only scene (F6): the compass and the map over the reservoir's own
## heights, without the game. WASD moves, Q/E turns, F toggles "casting",
## Tab opens the map; click to set a pin, P steps pins. It builds the place
## but does not draw it.

const MapCatalog := preload("res://maps/MapCatalog.gd")
const GeoFrame := preload("res://scripts/geo/GeoFrame.gd")
const FieldPins := preload("res://scripts/geo/FieldPins.gd")
const MapData := preload("res://scripts/geo/MapData.gd")
const CompassStrip := preload("res://ui/CompassStrip.gd")
const FieldMap := preload("res://ui/FieldMap.gd")

## Untyped: the place's own methods are called on it.
var world
var at := Vector2.ZERO
var yaw := 0.0
var casting := false
var pins := FieldPins.new()
var compass := CompassStrip.new()
var map := FieldMap.new()


func _ready() -> void:
	world = MapCatalog.create(MapCatalog.DEFAULT)
	world.make()
	var start: Dictionary = world.spawn()
	at = GeoFrame.flat(world, start.position)
	yaw = float(start.yaw)
	pins.replace(pins.gather(world))
	var geo := GeoFrame.new({"map_id": world.place_id})
	var reach: float = world.walk_radius
	var picture: MapData = MapData.from_heights(Callable(world, "height"), Rect2(-reach, -reach, reach * 2.0, reach * 2.0),
		1.0, "산빛 저수지 height() 표본")
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(compass)
	compass.setup(geo, pins, _state)
	layer.add_child(map)
	map.setup(geo, pins, picture, _state)
	map.can_open = func() -> bool: return not casting


func _state() -> Dictionary:
	return {"screen": "map" if map.visible else "play", "phase": "wait" if casting else "idle",
		"helm_up": false, "at": at, "yaw": yaw}


func _process(dt: float) -> void:
	if map.visible:
		return
	var ahead := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(cos(yaw), -sin(yaw))
	at += ahead * (float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))) * 4.0 * dt
	at += right * (float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))) * 4.0 * dt
	yaw += (float(Input.is_physical_key_pressed(KEY_Q)) - float(Input.is_physical_key_pressed(KEY_E))) * 1.9 * dt


func _unhandled_key_input(e: InputEvent) -> void:
	var key := e as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_F:
		casting = not casting


func _exit_tree() -> void:
	if is_instance_valid(world) and not world.is_inside_tree():
		world.free()
