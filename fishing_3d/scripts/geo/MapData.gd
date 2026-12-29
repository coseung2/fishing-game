extends RefCounted
## The picture under the pins, handed to the map by whoever has it. It must
## come from the real place (a top-down shot, or the place's own heights).
## Without one the map says so and shows only the grid and the pins.

var texture: Texture2D
## The flat world metres (x, z) that the picture covers.
var bounds := Rect2()
## Where the picture came from. Required, and shown on the map.
var source := ""


func _init(picture: Texture2D = null, covers := Rect2(), from := "") -> void:
	texture = picture
	bounds = covers
	source = from


func is_ready() -> bool:
	return texture != null and bounds.size.x > 0.0 and bounds.size.y > 0.0 and source != ""


## Shading and water depth from the place's own height(x, z). This reads every
## cell at once: measure it before calling it during play.
## `boards`, when given, says whether something to walk on stands over the
## water at (x, z): a jetty, a breakwater, a deck.
static func from_heights(height: Callable, covers: Rect2, cell: float, from: String, boards := Callable()) -> RefCounted:
	var wide := maxi(1, ceili(covers.size.x / cell))
	var high := maxi(1, ceili(covers.size.y / cell))
	var image := Image.create_empty(wide, high, false, Image.FORMAT_RGB8)
	for j in high:
		for i in wide:
			var x := covers.position.x + (i + .5) * cell
			var z := covers.position.y + (j + .5) * cell
			var h := float(height.call(x, z))
			var tone: Color
			if h < 0.0 and boards.is_valid() and boards.call(x, z):
				tone = Color(.62, .58, .50)
			elif h < 0.0:
				tone = Color(.16, .36, .42).lerp(Color(.04, .10, .16), clampf(-h / 3.0, 0.0, 1.0))
			else:
				var slope := h - float(height.call(x - cell, z - cell))
				var lit := clampf(1.0 + slope * .35 / cell, .6, 1.4)
				tone = Color(.30, .36, .22).lerp(Color(.48, .46, .36), clampf(h / 8.0, 0.0, 1.0))
				tone = Color(tone.r * lit, tone.g * lit, tone.b * lit)
			image.set_pixel(i, j, tone)
	var made: GDScript = load("res://scripts/geo/MapData.gd")
	return made.new(ImageTexture.create_from_image(image),
		Rect2(covers.position, Vector2(wide, high) * cell), from)
