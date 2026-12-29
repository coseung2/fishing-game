extends "res://tools/CheckedTree.gd"
## CI: (?m)^Portrait frames: 160 species, [1-9]\d* checks, 0 failures$
## The portrait camera must hold every species' drawn model with room to spare,
## and the frame whose edge it touched must be wider than the default one.
const Specimen := preload("res://Specimen.gd")
const FishPortraits := preload("res://ui/FishPortraits.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("PORTRAIT_FRAME_FAIL: " + what)


func _run() -> void:
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	_check(catalog.size() == 160, "the whole catalog is present")
	_check(FishPortraits.FRAME_MARGIN >= .04, "the widening frame keeps at least 4% on every side")
	var default_frame := {"center": Vector2.ZERO, "size": FishPortraits.FRAME_SIZE}
	var untouched := [3, 61, 121, 153] # Bass, conger, cod and filefish keep their old frame.
	var seen := {}
	for row in FishPortraits.WIDE_ROWS:
		_check(not seen.has(row) and row >= 0 and row < catalog.size(), "listed row %d is a unique catalog row" % row)
		seen[row] = true
	for row in catalog.size():
		var species: Dictionary = catalog[row]
		var label: String = "%s (No. %d)" % [species.name, row + 1]
		var fish := Specimen.new()
		root.add_child(fish)
		fish.setup(row, float(species.nominal_cm), 0)
		fish.rotation.y = 0.16
		await process_frame
		await process_frame
		var bounds := FishPortraits.model_bounds(fish)
		_check(bounds.size.x > 0.0 and bounds.size.y > 0.0, label + " has drawn bounds")
		var frame := FishPortraits.frame_for(bounds)
		_check(FishPortraits.fits_frame(bounds, frame, .04), label + " fits its fitted frame with 4% to spare: " + str(bounds) + " in " + str(frame))
		if seen.has(row):
			_check(not FishPortraits.fits_frame(bounds, default_frame, .04), label + " is wider than the default frame")
		if row in untouched:
			_check(FishPortraits.fits_frame(bounds, default_frame), label + " already fits the default frame")
		fish.free()
	# A frame moved off its bounds no longer holds them.
	var sample := Rect2(-0.4, -0.2, 0.8, 0.5)
	var fitted := FishPortraits.frame_for(sample)
	_check(FishPortraits.fits_frame(sample, fitted, .04), "a fitted frame holds its bounds")
	_check(not FishPortraits.fits_frame(sample, {"center": Vector2(0.2, 0.0), "size": fitted.size}, .04), "a shifted frame does not")
	# The frame rule's own edge test notices the outermost 2 px and nothing else.
	var raw := PackedByteArray()
	raw.resize(FishPortraits.SIZE.x * FishPortraits.SIZE.y * 4)
	_check(not FishPortraits._raw_near_edge(raw), "an empty frame does not touch its edge")
	raw[1 * 4 + 3] = 255
	_check(FishPortraits._raw_near_edge(raw), "alpha one pixel inside the frame's edge counts")
	raw[1 * 4 + 3] = 0
	var middle := ((FishPortraits.SIZE.y / 2) * FishPortraits.SIZE.x + FishPortraits.SIZE.x / 2) * 4
	raw[middle + 3] = 255
	_check(not FishPortraits._raw_near_edge(raw), "alpha in the middle does not touch its edge")
	# Raised cache keys cannot hand out a texture drawn under the old rule.
	var portraits := FishPortraits.new()
	_check(portraits._cache_key("book:1:10.0:0") != "book:1:10.0:0", "portrait cache keys carry the current version")
	print("Portrait frames: %d species, %d checks, %d failures" % [catalog.size(), checks, failures])
	portraits.free()
	quit(0 if failures == 0 else 1)
