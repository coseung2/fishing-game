class_name NetworkClient
extends Node

signal connected_to_server()
signal connection_failed()
signal disconnected_from_server()

var connected := false

func connect_to_server(host: String, port: int) -> bool:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host, port)
	if err != OK:
		push_error("[CLIENT] create_client failed: %d" % err)
		return false
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(func():
		connected = true
		connected_to_server.emit()
		print("[CLIENT] connected to %s:%d" % [host, port])
	)
	multiplayer.connection_failed.connect(func():
		connected = false
		connection_failed.emit()
		push_error("[CLIENT] connection failed")
	)
	multiplayer.server_disconnected.connect(func():
		connected = false
		disconnected_from_server.emit()
		print("[CLIENT] disconnected from server")
	)
	return true

func disconnect_from_server() -> void:
	if not connected:
		return
	multiplayer.multiplayer_peer = null
	connected = false
	print("[CLIENT] disconnected")
