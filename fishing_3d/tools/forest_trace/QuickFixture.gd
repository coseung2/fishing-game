extends SceneTree
## Synthetic state machine only; this does not render/build a game map.
const Quick := preload("TravelQuick.gd")
const Trace := preload("TravelTrace.gd")

class MockGame extends Node:
	var map_id := "tidal_flat"
	var screen := "intro"
	var _travel_to := ""
	var _cover_node := CanvasLayer.new()
	var controls := Quick.new()
	var ids := ["sanbit_reservoir","mist_valley","tidal_flat"]
	var entered: Array[String] = []
	func _ready() -> void:
		add_child(_cover_node)
		_cover_node.visible = false
		controls.setup(ids)
	func _process(_dt: float) -> void:
		controls.tick(self)
	func _input(e: InputEvent) -> void:
		if not e is InputEventKey or not e.pressed: return
		if e.keycode == KEY_ESCAPE and screen == "play":
			screen = "pause"
			_travel_to = ""
		elif e.keycode in [KEY_LEFT,KEY_RIGHT] and screen in ["intro","pause"]:
			var at := ids.find(map_id if _travel_to == "" else _travel_to)
			_travel_to = ids[posmod(at + (1 if e.keycode==KEY_RIGHT else -1),ids.size())]
		elif e.keycode == KEY_ENTER and screen in ["intro","pause"]:
			if _travel_to == "": screen = "play"; return
			entered.append(_travel_to)
			Trace.begin(map_id,_travel_to)
			# Simulate finished trace only, no claimed loading latency.
			for n: String in ["catalog_create_end","worker_make_end","bake_key_accepted","bake_variant_end","add_ready_end","menu_play_end","cover_input_gate_open","fade_done","uncovered_post_draw"]: Trace.mark(n)
			for i in 6: Trace.mark("settle_logical",i+1)
			Trace.mark("bake_parts",1)
			map_id = _travel_to
			_travel_to = ""
			screen = "play"
			Trace.finish("synthetic_only")

func _initialize() -> void:
	Quick.requested = true
	Quick.boot_ready = true
	Quick.source = "sanbit_reservoir"
	Quick.destination = "mist_valley"
	Quick.rounds = 2
	Quick.profile_root = OS.get_cmdline_user_args()[0]
	assert(Quick.make_route("tidal_flat",Quick.source,Quick.destination,2) == ["sanbit_reservoir","mist_valley","sanbit_reservoir","mist_valley","sanbit_reservoir"])
	assert(not Quick.leg_valid({},Quick.source,Quick.destination))
	root.add_child.call_deferred(MockGame.new())
	create_timer(5.0).timeout.connect(func(): quit(9))
