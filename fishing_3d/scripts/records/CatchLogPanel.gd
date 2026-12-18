extends PanelContainer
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


func _init() -> void:
	custom_minimum_size = Vector2(520, 0)
	var body := VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 8)
	_title.add_theme_font_size_override(&"font_size", 24)
	body.add_child(_title)
	_lines.add_theme_constant_override(&"separation", 4)
	body.add_child(_lines)
	add_child(body)


## The list of fish with records, titled with how many kinds of fish and
## how many catches in all.
func show_list(book: CatchLog, catalog: Array) -> void:
	var kinds := book.species().size()
	var title := TITLE if kinds == 0 else "%s · %d종 · 총 %d마리" % [TITLE, kinds, book.count()]
	_fill(title, View.summary(book, catalog))


## One fish: its records, then the conditions learned for it.
func show_fish(book: CatchLog, catalog: Array, species_id: String, fish_name: String) -> void:
	var lines := View.records(book, catalog, species_id)
	var known := View.learned(book, species_id)
	if not known.is_empty():
		lines.append("알아낸 조건")
		lines.append_array(known)
	_fill("%s · %s" % [TITLE, fish_name], lines)


## The requests, done ones marked, titled under the log with how many are done.
func show_requests(book: CatchLog, catalog: Array) -> void:
	var done := Requests.done_ids(book, catalog).size()
	_fill("%s · %s · %d/%d 완료" % [TITLE, REQUESTS_TITLE, done, Requests.LIST.size()], Requests.lines(book, catalog))


## What the page shows now, title first.
func shown() -> PackedStringArray:
	var out := PackedStringArray([_title.text])
	for child in _lines.get_children():
		if child is Label and not child.is_queued_for_deletion():
			out.append(child.text)
	return out


func _fill(title: String, lines: PackedStringArray) -> void:
	_title.text = title
	for child in _lines.get_children():
		_lines.remove_child(child)
		child.free()
	for text in lines:
		var label := Label.new()
		label.text = text
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lines.add_child(label)
