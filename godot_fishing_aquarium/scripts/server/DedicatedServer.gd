extends Node

const NetworkConfigScript := preload("res://scripts/net/NetworkConfig.gd")
const NetworkServerScript := preload("res://scripts/net/NetworkServer.gd")
const ServerWorldScript := preload("res://scripts/server/ServerWorld.gd")
const HotspotManagerScript := preload("res://scripts/server/HotspotManager.gd")
const ServerFightManagerScript := preload("res://scripts/server/ServerFightManager.gd")

var network  # NetworkServer
var world  # ServerWorld
var hotspot  # HotspotManager
var fight_manager  # ServerFightManager

func _ready() -> void:
	print("[SERVER] Fishing Aquarium Dedicated Server booting...")

	world = ServerWorldScript.new()
	add_child(world)

	network = NetworkServerScript.new()
	add_child(network)
	network.peer_joined.connect(_on_peer_joined)
	network.peer_left.connect(_on_peer_left)

	hotspot = HotspotManagerScript.new()
	add_child(hotspot)
	world.hotspot_data_provider = Callable(hotspot, "get_snapshot_data")
	world.hotspot_manager = hotspot

	fight_manager = ServerFightManagerScript.new()
	add_child(fight_manager)
	world.fight_manager = fight_manager

	var port := NetworkConfigScript.DEFAULT_PORT
	if "--port" in OS.get_cmdline_args():
		var idx := OS.get_cmdline_args().find("--port")
		if idx >= 0 and idx + 1 < OS.get_cmdline_args().size():
			port = int(OS.get_cmdline_args()[idx + 1])

	if not network.start_server(port, NetworkConfigScript.MAX_CLIENTS):
		push_error("[SERVER] failed to start")
		get_tree().quit(1)

func _on_peer_joined(peer_id: int) -> void:
	world.spawn_player(peer_id)

func _on_peer_left(peer_id: int) -> void:
	world.despawn_player(peer_id)
	fight_manager.end_fight(peer_id)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		network.stop_server()
		get_tree().quit()
