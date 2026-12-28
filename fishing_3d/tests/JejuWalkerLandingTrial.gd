extends 'res://tests/MapCatalogTrial.gd'
## Independent randomized high-quay run for local headless diagnosis.
## The full MapCatalogTrial uses the recorded Jeju individual in its CI gate;
## this replay deliberately leaves Individual.new_seed() random.

func _jeju_kick_seed() -> int:
	# No override of the actual individual seeded by the game.
	return 0

func exercise(path: String) -> void:
	var game = load('res://Lake.tscn').instantiate()
	game.save_path = path
	root.add_child(game)
	await process_frame
	game.set_audio(true)
	for id in ['jeju_rocks', 'estuary_breakwater']:
		await visit(game, MapCatalog.find(id))
	game.set_audio(false)
	game.queue_free()
	await process_frame
