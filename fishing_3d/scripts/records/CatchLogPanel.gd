extends "res://ui/Page.gd"
## A page of the catch log (CatchLog): the list of fish with records, one
## fish's records and learned conditions, or the requests read from the log. It only shows what it is given;
## whoever opens it owns the log, the catalog and closing it.

const CatchLog = preload("res://scripts/records/CatchLog.gd")
const View = preload("res://scripts/records/CatchLogView.gd")
const Requests = preload("res://scripts/records/Requests.gd")

const TITLE := "조과 일지"
const REQUESTS_TITLE := "의뢰"

var _title := Label.new()
var _lines := VBoxContainer.new()
## The lines slide in their own frame once there are more than the screen holds.
var _slide := ScrollContainer.new()
var _column := VBoxContainer.new()
var _foot := Label.new()
## What lies round the column: the pane's own room and the page's margins.
const ROUND := 56.0 + 50.0
## How far a key slides the lines.
const STEP := 96


func _init() -> void:
	super()
	frame(TITLE)
	var middle := CenterContainer.new()
	middle.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_child(middle)
	var pane := PanelContainer.new()
	pane.mouse_filter = MOUSE_FILTER_IGNORE
	pane.add_theme_stylebox_override(&"panel", Kit.roomy("hide", Vector2(36, 28)))
	pane.custom_minimum_size = Vector2(820, 440)
	middle.add_child(pane)
	_column.add_theme_constant_override(&"separation", 14)
	pane.add_child(_column)
	Kit.words(_title, 24)
	_title.add_theme_font_override(&"font", Kit.BOLD)
	_column.add_child(_title)
	_column.add_child(Kit.rule())
	_slide.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_slide.size_flags_vertical = SIZE_EXPAND_FILL
	_column.add_child(_slide)
	_lines.add_theme_constant_override(&"separation", 6)
	_lines.size_flags_horizontal = SIZE_EXPAND_FILL
	_slide.add_child(_lines)
	_lines.minimum_size_changed.connect(_fit)
	resized.connect(_fit)
	Kit.words(_foot, 15, Kit.CREAM_SOFT)
	_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_column.add_child(_foot)


## As tall as the lines are, while the screen has room for them.
func _fit() -> void:
	var other := _column.get_combined_minimum_size().y - _slide.custom_minimum_size.y
	var room := maxf(80.0, size.y - STRIP - ROUND - other)
	var tall := minf(_lines.get_combined_minimum_size().y, room)
	if not is_equal_approx(tall, _slide.custom_minimum_size.y): _slide.custom_minimum_size.y = tall


## Up and down keys: the lines slide a few at a time.
func slide(step: int) -> void:
	_slide.scroll_vertical += step * STEP


## What stands under the lines: which page this is and how to turn it.
func say_foot(words: String) -> void:
	_foot.text = words


## The list of fish with records, titled with how many kinds of fish and
## how many catches in all.
func show_list(book: CatchLog, catalog: Array) -> void:
	var kinds := book.species().size()
	var title := TITLE if kinds == 0 else "%s: %d종, 총 %d마리" % [TITLE, kinds, book.count()]
	_fill(title, View.summary(book, catalog))


## One fish: its records, then the conditions learned for it.
func show_fish(book: CatchLog, catalog: Array, species_id: String, fish_name: String) -> void:
	var lines := View.records(book, catalog, species_id)
	var known := View.learned(book, species_id)
	if not known.is_empty():
		lines.append("알아낸 조건")
		lines.append_array(known)
	_fill("%s: %s" % [TITLE, fish_name], lines)


## The requests, done ones marked, titled under the log with how many are done.
func show_requests(book: CatchLog, catalog: Array) -> void:
	var done := Requests.done_ids(book, catalog).size()
	_fill("%s: %s %d/%d 완료" % [TITLE, REQUESTS_TITLE, done, Requests.LIST.size()], Requests.lines(book, catalog))


## What the page shows now, title first.
func shown() -> PackedStringArray:
	var out := PackedStringArray([_title.text])
	for child in _lines.get_children():
		if child is Label and not child.is_queued_for_deletion():
			out.append(child.text)
	return out


func _fill(title: String, lines: PackedStringArray) -> void:
	_title.text = title
	_slide.scroll_vertical = 0
	for child in _lines.get_children():
		_lines.remove_child(child)
		child.free()
	for text in lines:
		var label := say(text, 18)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lines.add_child(label)
