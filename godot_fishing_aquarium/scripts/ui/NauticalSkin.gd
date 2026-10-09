extends RefCounted
## Nine-slice regions from original raster artwork. Borders keep their proportions.
const TEXTURE_PATH := "res://assets/ui/production/nautical_panels_v01.png"
const REGIONS := {
	"normal": Rect2(46, 104, 692, 325),
	"focus": Rect2(802, 104, 694, 325),
	"dark": Rect2(46, 570, 690, 331),
	"paper": Rect2(804, 570, 689, 331),
}
var texture: Texture2D


func _init() -> void:
	texture = load(TEXTURE_PATH)


func style(key: String) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = texture
	box.region_rect = REGIONS[key]
	box.set_texture_margin_all(16.0)
	box.set_content_margin_all(12.0)
	return box


func apply_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", style("normal"))
	button.add_theme_stylebox_override("hover", style("focus"))
	button.add_theme_stylebox_override("pressed", style("focus"))
	button.add_theme_stylebox_override("focus", style("focus"))
	var disabled := style("normal")
	disabled.modulate_color = Color(.5,.6,.63)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_font_size_override("font_size", 15)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func draw_panel(canvas: CanvasItem, key: String, rect: Rect2, tint: Color = Color.WHITE) -> void:
	var source: Rect2 = REGIONS[key]
	var source_edge := 76.0 if key == "normal" or key == "focus" else 48.0
	var edge := minf(16.0 if key == "normal" or key == "focus" else 10.0, rect.size.y * 0.25)
	var sx := [source.position.x, source.position.x + source_edge, source.end.x - source_edge, source.end.x]
	var sy := [source.position.y, source.position.y + source_edge, source.end.y - source_edge, source.end.y]
	var dx := [rect.position.x, rect.position.x + edge, rect.end.x - edge, rect.end.x]
	var dy := [rect.position.y, rect.position.y + edge, rect.end.y - edge, rect.end.y]
	for y in 3:
		for x in 3:
			canvas.draw_texture_rect_region(texture, Rect2(dx[x], dy[y], dx[x+1]-dx[x], dy[y+1]-dy[y]), Rect2(sx[x], sy[y], sx[x+1]-sx[x], sy[y+1]-sy[y]), tint)
