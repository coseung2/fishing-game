extends 'res://tests/MapCatalogTrial.gd'
## Focused, repeatable high-quay reproducer for local headless diagnosis.
## The full MapCatalogTrial already runs both of these through its CI gate.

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
