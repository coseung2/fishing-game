extends "res://tests/FirstHourTrial.gd"
## CI: (?m)^FirstHourPlacesTrial: [1-9]\d* checks, 0 failures$


func exercise() -> void:
	await open_game(folder)
	for id in Maps.ids():
		var old_id: String = lake.map_id
		var old_nodes: Array = lake.w.find_children("*", "", true, false)
		old_nodes.append(lake.w)
		if not check(lake.travel(id), id + " 이동"): return
		for step in 5:
			await physics_frame
			lake._physics_process(DT)
			lake._process(DT)
		check(lake.map_id == id and lake.w.place_id == id and lake.w.is_inside_tree(), id + " 도착")
		check(lake.p.position.is_finite() and lake.p.position.distance_to(lake.w.spawn().position) < 1.0,
			id + " 시작 지점")
		if old_id != id:
			var left := old_nodes.filter(is_instance_valid)
			check(left.is_empty(), "%s 떠난 뒤 노드 %d개 남음" % [old_id, left.size()])
	await close_game()
