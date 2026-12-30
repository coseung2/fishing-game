extends "res://Lake.gd"
## Keep real Lake startup, reader ownership, Thread, save, and teardown;
## only the headless renderer choice, destination terrain and final quit are replaced.
var built_ids: Array[String] = []
var released := Semaphore.new()
var quit_visits := 0
var closing_on_map := ""

class Place extends Node3D:
	var released: Semaphore
	func make() -> void:
		released.wait()

func _builds_ahead() -> bool: return true

func _new_ahead(id: String) -> Node3D:
	built_ids.append(id)
	var next := Place.new()
	next.released = released
	return next

func _finish_quit() -> void:
	quit_visits += 1
	closing_on_map = map_id
