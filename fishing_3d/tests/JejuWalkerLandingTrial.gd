extends 'res://tests/MapCatalogTrial.gd'
## CI: (?m)^JEJU_WALKER_LANDING: 62 checks, 0 failures$
## The full MapCatalogTrial uses the recorded Jeju individual in its CI gate;
## this replay deliberately leaves Individual.new_seed() random.

func _jeju_kick_seed() -> int:
	# No override of the actual individual seeded by the game.
	return 0

func print_summary() -> void:
	print("JEJU_WALKER_LANDING: %d checks, %d failures" % [checks, failures])

func exercise(path: String) -> void:
	var before := Node.get_orphan_node_ids()
	var game = load('res://Lake.tscn').instantiate()
	game.save_path = path
	game.aquarium_save_path = path.get_base_dir().path_join("decor.json")
	game._shop_profile_dir = path.get_base_dir()
	root.add_child(game)
	await process_frame
	game.set_audio(true)
	for id in ['jeju_rocks', 'estuary_breakwater']:
		await visit(game, MapCatalog.find(id))
	game.set_audio(false)
	game.queue_free()
	await process_frame
	for id in Node.get_orphan_node_ids():
		check(id in before, "장면을 닫은 뒤 남은 고아 노드: %s" % instance_from_id(id))
