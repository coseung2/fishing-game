class_name NetworkServer
extends Node

signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)

var started := false

func start_server(port: int, max_clients: int = 200) -> bool:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, max_clients)
	if err != OK:
		push_error("[SERVER] create_server failed: %d" % err)
		return false
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	started = true
	print("[SERVER] listening on port %d max=%d" % [port, max_clients])
	return true

func stop_server() -> void:
	if not started:
		return
	multiplayer.multiplayer_peer = null
	started = false
	print("[SERVER] stopped")

func _on_peer_connected(peer_id: int) -> void:
	print("[SERVER] peer joined: %s" % peer_id)
	peer_joined.emit(peer_id)

func _on_peer_disconnected(peer_id: int) -> void:
	print("[SERVER] peer left: %s" % peer_id)
	peer_left.emit(peer_id)
