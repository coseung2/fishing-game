extends PanelContainer
## The first lesson's cue: one key and a few words, no wider than they are
## (FirstLesson says which). Low in the middle, clear of what the HUD draws.
const Kit := preload("res://ui/Kit.gd")
const KeyGuide := preload("res://ui/KeyGuide.gd")
## How the pictures are read out.
const SPOKEN := {"icon:mouse_left": "왼쪽 버튼", "icon:mouse_right": "오른쪽 버튼", "icon:reel": "릴 버튼"}
## How far over the bottom edge it stands: over the power ring, and in a fight
## over the ring that shows the fish's move and its arrow.
const LOW := 152.0
const OVER_MOVES := 288.0

## What it says, as a line of KeyGuide, or [].
var line := []
var _row := HBoxContainer.new()
var _caps: Control = HBoxContainer.new()
var _word := Label.new()


func _init() -> void:
	name = &"LessonCue"
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_stylebox_override(&"panel", Kit.roomy("tin", Vector2(16, 6)))
	_row.mouse_filter = MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override(&"separation", 9)
	add_child(_row)
	_row.add_child(_caps)
	Kit.words(_word, 17).add_theme_font_override(&"font", Kit.FONT)
	_word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_word.accessibility_name = "처음 낚시 안내"
	_word.set("accessibility_live", int(DisplayServer.LIVE_POLITE))
	_row.add_child(_word)
	hide()


func say(next: Array) -> void:
	visible = not next.is_empty()
	if next == line: return
	line = next
	if next.is_empty(): return
	_caps.free()
	_caps = KeyGuide.caps(next[0], 17, 26)
	_row.add_child(_caps)
	_row.move_child(_caps, 0)
	_word.text = next[1]
	_word.accessibility_description = "%s, %s" % [" ".join(PackedStringArray(next[0].map(func(key: String) -> String: return SPOKEN.get(key, key)))), next[1]]


## The words on it, or "" while it is away.
func words() -> String:
	return str(line[1]) if visible and not line.is_empty() else ""


## Puts it over the bottom edge, or over the words of the sign by the dock.
func place(canvas: Vector2, over_moves: bool, sign_prompt: Control) -> void:
	size = get_combined_minimum_size()
	var foot := canvas.y - (OVER_MOVES if over_moves else LOW)
	if sign_prompt != null and sign_prompt.visible: foot = minf(foot, sign_prompt.global_position.y - 14.0)
	position = Vector2((canvas.x - size.x) * .5, foot - size.y).round()
