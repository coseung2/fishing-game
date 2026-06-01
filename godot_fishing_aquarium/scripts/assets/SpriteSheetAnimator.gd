class_name SpriteSheetAnimator
extends RefCounted


static func configure(sprite: Sprite2D, asset: Dictionary) -> void:
	if sprite == null or asset.is_empty():
		return
	sprite.texture = asset.get("texture", null)
	sprite.region_enabled = true
	sprite.centered = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	apply_frame(sprite, asset, 0.0)


static func apply_frame(sprite: Sprite2D, asset: Dictionary, time_seconds: float) -> void:
	if sprite == null or asset.is_empty() or sprite.texture == null:
		return
	var cell_width: int = int(asset.get("cell_width", 0))
	var cell_height: int = int(asset.get("cell_height", 0))
	var frames: int = max(1, int(asset.get("frames", 1)))
	var columns: int = max(1, int(asset.get("columns", frames)))
	var fps: float = max(1.0, float(asset.get("fps", 8)))
	var frame_offset: int = max(0, int(asset.get("frame_offset", 0)))
	if cell_width <= 0 or cell_height <= 0:
		return
	var frame: int = frame_offset + int(floor(time_seconds * fps)) % frames
	_apply_frame_number(sprite, asset, frame)


static func apply_frame_index(sprite: Sprite2D, asset: Dictionary, frame_index: int) -> void:
	if sprite == null or asset.is_empty() or sprite.texture == null:
		return
	var frames: int = max(1, int(asset.get("frames", 1)))
	var frame_offset: int = max(0, int(asset.get("frame_offset", 0)))
	_apply_frame_number(sprite, asset, frame_offset + clampi(frame_index, 0, frames - 1))


static func _apply_frame_number(sprite: Sprite2D, asset: Dictionary, frame: int) -> void:
	var cell_width: int = int(asset.get("cell_width", 0))
	var cell_height: int = int(asset.get("cell_height", 0))
	var columns: int = max(1, int(asset.get("columns", 1)))
	if cell_width <= 0 or cell_height <= 0:
		return
	var col: int = frame % columns
	var row: int = frame / columns
	sprite.region_rect = Rect2(col * cell_width, row * cell_height, cell_width, cell_height)
