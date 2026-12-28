extends "res://Lake.gd"
## Independent opt-in real game entry. No catalog change or production save.
const DalaMap := preload("res://maps/dala_sunset/DalaMap.gd")
const TRIAL_DIR := "user://dala_sunset/"

# The base Lake constructor allocates a not-yet-parented reservoir and picker,
# each with member-owned nodes before setup. Dispose exactly these two graphs.
func _dispose_default(root_node: Node) -> void:
	var orphans: Array[Node] = []
	for prop in root_node.get_property_list():
		if (int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0: continue
		var value: Variant = root_node.get(prop.name)
		if value is Node and is_instance_valid(value):
			var node: Node = value
			if node != root_node and node.get_parent() == null and not orphans.has(node):
				orphans.append(node)
	for node in orphans:
		if is_instance_valid(node): node.free()
	root_node.free()

func _init() -> void:
	_dispose_default(w)
	_dispose_default(picker)
	picker = preload("res://maps/dala_sunset/DalaPicker.gd").new()
	w = DalaMap.new()
	map_id = DalaMap.ID
	w.enable_private_construction_rng()
	w.name = 'Place_' + DalaMap.ID
	save_path = TRIAL_DIR + 'journal.json'
	aquarium_save_path = TRIAL_DIR + 'aquarium_decor.json'
	_shop_profile_dir = TRIAL_DIR

func _ready():
	# Only the trial's own folder is made; a test that points save_path
	# elsewhere before _ready gets nothing in user://dala_sunset/.
	if save_path.begins_with(TRIAL_DIR):
		DirAccess.make_dir_recursive_absolute(TRIAL_DIR)
	super()
	p.eye.fov = 68.0
	_add_credits()
	clock.minute = 17 * 60 + 10
	weather.current = Weathers.CLEAR
	_sync_bite_conditions()

func place_title() -> String:
	return '달아항 · 동지 일몰 시범' if w is DalaMap else super()

func _tick_conditions(dt: float) -> void:
	if w is DalaMap:
		clock.minute = 17 * 60 + 10
		weather.current = Weathers.CLEAR
		_sync_bite_conditions()
	else:
		super(dt)

func _add_credits() -> void:
	var credit:=Label.new()
	credit.name="DalaDataCredit"
	credit.text="Copernicus DEM GLO-30  ·  © OpenStreetMap contributors (ODbL)"
	credit.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ui.add_child(credit)
	credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	credit.offset_left=-485
	credit.offset_top=-26
	credit.offset_right=-12
	credit.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	credit.add_theme_font_size_override("font_size",12)
	credit.modulate=Color(1,1,1,.77)


# Single opt-in pilot: no public-map travel or hour change from its private card.
func choose_place(_step: int) -> void:
	pass
func travel(_id: String) -> bool:
	return false
func choose_outing(_step: int) -> bool:
	return false
