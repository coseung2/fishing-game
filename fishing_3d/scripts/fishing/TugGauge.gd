extends CanvasLayer
## The bottom gauge of a tug fight (Angling.tug_mode): the load against the
## weakest link of the tackle, the line out against the spool, and the drag
## with its heat. Graphics and short labels only; it shows nothing else and
## only while a tug fight is on the play screen.

const FONT := preload("res://Gowun.ttf")
const TugFight := preload("res://scripts/fishing/TugFight.gd")
const SEA := Color("34b39a")
const SUN := Color("d68917")
const RED := Color("ee6281")
const WHITE := Color("f5f6ed")
const FAINT := Color("ffffff2e")
const WIDE := 600.0
const TALL := 108.0

## The Angling node whose fight this shows.
var angling: Node = null
## Where the last frame put each limit's mark on the load bar, for tests:
## "line" and "hook" to [x of the mark, or -1 past the bar's end; the word].
var marks := {}
var panel := Control.new()
var box := preload("res://ui/Kit.gd").skin('tin')


func _ready() -> void:
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.draw.connect(_paint)


func _showing() -> bool:
	if angling == null or angling.get("tug") == null or angling.get("phase") != "fight":
		return false
	var host := angling.get_parent()
	return host == null or host.get("screen") == "play"


func _process(_dt: float) -> void:
	var on := _showing()
	if panel.visible != on:
		panel.visible = on
	if on:
		panel.queue_redraw()


func _text(at: Vector2, said: String, px: int, color: Color = WHITE) -> void:
	panel.draw_string(FONT, at + Vector2(0, px * 0.34), said, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _bar(at: Vector2, width: float, tall: float, share: float, color: Color) -> void:
	panel.draw_rect(Rect2(at, Vector2(width, tall)), FAINT)
	var filled := clampf(share, 0.0, 1.0) * width
	if filled > 0.5:
		panel.draw_rect(Rect2(at, Vector2(filled, tall)), color)


func _native_load(f) -> void:
	var base:=Vector2(42,panel.size.y-164)
	var up:=Vector2.UP
	panel.draw_line(base-up*3,base+up*175,Color('07181de3'),14)
	for row in [[0,29,SUN,'느슨'],[31,135,SEA,'적정'],[137,172,RED,'파단 위험']]:
		panel.draw_line(base+up*row[0],base+up*row[1],row[2],8)
		var pos:Vector2=base+up*((row[0]+row[1])*.5)+Vector2(18,0)
		panel.draw_string_outline(FONT,pos+Vector2(0,5),row[3],HORIZONTAL_ALIGNMENT_LEFT,-1,16,4,Color.BLACK)
		_text(pos,row[3],16)
	var r:=clampf(f.ratio,0,1)
	var y:=remap(r,0,.10,0,30) if r<.10 else (remap(r,.10,.75,30,136) if r<.75 else remap(r,.75,1,136,172))
	var mark:=base+up*y
	panel.draw_line(mark-Vector2(14,0),mark+Vector2(14,0),Color.BLACK,8)
	panel.draw_line(mark-Vector2(12,0),mark+Vector2(12,0),WHITE,4)
	if f.drag_notice>0: _text(base+Vector2(-8,24),'드래그 %.1f kgf'%f.drag(),16)

func _paint() -> void:
	if not _showing():
		return
	var f: TugFight = angling.get("tug")
	if angling.native_fight():
		_native_load(f)
		return
	var space := panel.size
	var o := Vector2((space.x - WIDE) * 0.5, space.y - TALL - 18.0)
	panel.draw_style_box(box, Rect2(o, Vector2(WIDE, TALL)))

	# Load: the bar runs to a quarter past the weakest link; the white marks
	# are the line's and the hook's limits, each named; the amber notch is
	# where the drag gives.
	var limit := maxf(f.limit(), 0.01)
	var top := limit * 1.25
	var share := f.tension / limit
	var load_color := SEA.lerp(SUN, smoothstep(0.55, 0.8, share)).lerp(RED, smoothstep(0.8, 0.95, share))
	var bar := o + Vector2(70, 22)
	var span := WIDE - 70 - 140
	_text(o + Vector2(18, 31), "장력", 16)
	_bar(bar, span, 18.0, f.tension / top, load_color)
	_limit_marks(f, bar, span, top)
	var notch := bar.x + span * clampf(f.drag_now() / top, 0.0, 1.0)
	panel.draw_colored_polygon(PackedVector2Array([Vector2(notch, bar.y + 19), Vector2(notch - 7, bar.y + 29),
		Vector2(notch + 7, bar.y + 29)]), SUN)
	# Under it: red as a link wears, amber as the line hangs loose.
	var strip := bar + Vector2(0, 32)
	panel.draw_rect(Rect2(strip, Vector2(span, 4)), FAINT)
	var worn := clampf(f.overload(), 0.0, 1.0)
	var loose := clampf(f.slack_time / TugFight.SLACK_LIMIT, 0.0, 1.0)
	if worn >= loose and worn > 0.0:
		panel.draw_rect(Rect2(strip, Vector2(span * worn, 4)), RED)
	elif loose > 0.0:
		panel.draw_rect(Rect2(strip, Vector2(span * loose, 4)), SUN)

	# Line out against what the spool holds.
	var out := o + Vector2(70, 72)
	var left := f.line / TugFight.SPOOL
	_text(o + Vector2(18, 78), "줄", 16)
	_bar(out, span, 12.0, left, SEA.lerp(RED, smoothstep(0.7, 0.95, left)))
	_text(out + Vector2(span + 10, 6), "%d m" % roundi(f.line), 16)

	# The drag: its setting on the dial, its heat in the bar below.
	var dial := o + Vector2(WIDE - 62, 44)
	panel.draw_arc(dial, 25.0, PI * 0.75, PI * 2.25, 40, FAINT, 7.0, true)
	var set_share := float(f.drag_step) / TugFight.DRAG_STEPS
	if set_share > 0.0:
		panel.draw_arc(dial, 25.0, PI * 0.75, PI * 0.75 + PI * 1.5 * set_share, 40, SUN, 7.0, true)
	var kg := "%.1f" % f.drag()
	var width := FONT.get_string_size(kg, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	_text(dial - Vector2(width * 0.5, 0), kg, 17)
	var said := "드랙"
	width = FONT.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	_text(dial + Vector2(-width * 0.5, 24), said, 13, Color(WHITE, 0.8))
	var heat := clampf(f.heat, 0.0, 1.0)
	_bar(o + Vector2(WIDE - 100, TALL - 16), 76.0, 6.0, heat, SUN.lerp(RED, smoothstep(0.5, 0.9, heat)))


## The two white limit marks on the load bar, the line's and the hook's, each
## named in a word. The nearer one (the weakest link) is the full mark, named
## on its left; the other is thinner and named on its right, or only named at
## the bar's end when it lies past it.
func _limit_marks(f: TugFight, bar: Vector2, span: float, top: float) -> void:
	marks = {}
	var near := f.weakest()
	for link in ["line", "hook"]:
		var word := "줄" if link == "line" else "바늘"
		var at: float = f.line_limit if link == "line" else f.hook_limit
		var width := FONT.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		if link == near:
			var x := bar.x + span * at / top
			panel.draw_line(Vector2(x, bar.y - 7), Vector2(x, bar.y + 25), WHITE, 3.0, true)
			_text(Vector2(x - 4.0 - width, bar.y - 12), word, 13)
			marks[link] = [x, word]
		elif at <= top:
			var x := bar.x + span * at / top
			panel.draw_line(Vector2(x, bar.y - 4), Vector2(x, bar.y + 22), Color(WHITE, 0.7), 1.5, true)
			_text(Vector2(x + 4.0, bar.y - 12), word, 13, Color(WHITE, 0.7))
			marks[link] = [x, word]
		else:
			var end := bar.x + span
			panel.draw_colored_polygon(PackedVector2Array([Vector2(end + 3, bar.y + 3), Vector2(end + 9, bar.y + 9),
				Vector2(end + 3, bar.y + 15)]), Color(WHITE, 0.7))
			_text(Vector2(end + 4.0, bar.y - 12), word, 13, Color(WHITE, 0.7))
			marks[link] = [-1.0, word]
