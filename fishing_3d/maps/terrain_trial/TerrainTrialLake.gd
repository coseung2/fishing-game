extends 'res://Lake.gd'
## The whole game opened on the Rust terrain trial (TerrainTrial.gd) instead
## of the reservoir, for trying it out. Lake.gd, MapCatalog.gd and every
## place stay as they are: this scene only swaps the world it starts in.
##   godot --path fishing_3d res://maps/terrain_trial/TerrainTrialLake.tscn
## The trial keeps its own catch journal, aquarium and shop wallet folder
## (user://terrain_trial/), so it never writes to the real save. The sign
## by the pad still travels to the real places; from there the trial is not
## in the list, so reopen this scene to come back.

const TerrainTrial := preload('res://maps/terrain_trial/TerrainTrial.gd')
const TRIAL_DIR := 'user://terrain_trial/'

func _init() -> void:
	# Lake.gd made the reservoir as its first world; it was never added to
	# the tree, so it is freed here and the trial takes its place.
	# Nodes it made in its member initializers (sun, the mirror's viewport
	# and camera) were never parented either, so they go first or they leak.
	if is_instance_valid(w):
		var orphans: Array[Node] = []
		for prop in w.get_property_list():
			# Script members only: reading engine properties such as
			# global_transform off a node outside the tree is an error.
			if (int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
				continue
			var value: Variant = w.get(prop.name)
			if is_instance_valid(value) and value is Node:
				var node: Node = value
				if node != w and node.get_parent() == null and not orphans.has(node):
					orphans.append(node)
		for node in orphans:
			if is_instance_valid(node):
				node.free()
		w.free()
	w = TerrainTrial.new()
	w.enable_private_construction_rng()
	w.name = 'Place_' + TerrainTrial.ID
	save_path = TRIAL_DIR + 'journal.json'
	aquarium_save_path = TRIAL_DIR + 'aquarium_decor.json'
	_shop_profile_dir = TRIAL_DIR

func _ready():
	# Only the trial's own folder is made; a test that points save_path
	# elsewhere before _ready gets nothing in user://terrain_trial/.
	if save_path.begins_with(TRIAL_DIR):
		DirAccess.make_dir_recursive_absolute(TRIAL_DIR)
	super()

func place_title() -> String:
	return 'Rust 지형 시범' if w is TerrainTrial else super()

## Leaving for the reservoir from the trial: Lake.travel() takes the
## reservoir's id (still map_id here, for its weather) as "already there",
## so clear it first; anything travel() refuses leaves map_id as it was.
func travel(id: String) -> bool:
	var from_trial: bool = w is TerrainTrial and id == map_id
	if from_trial and pending.is_empty() and not (screen in ['lift', 'release', 'result']):
		map_id = ''
	var moved: bool = super(id)
	if map_id == '':
		map_id = id
	return moved
