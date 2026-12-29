extends "res://tests/FirstHourTrial.gd"
## CI: (?m)^FirstHourRecoveryTrial: [1-9]\d* checks, 0 failures$


func exercise() -> void:
	const SAVED := '[{"id":5,"cm":24,"place":"bag"}]'
	const STAGED := '[{"id":1,"cm":50,"place":"bag"}]'
	for kind in ["empty", "broken", "partial", "backup", "staged"]:
		var profile := folder.path_join(kind)
		if not check(DirAccess.make_dir_absolute(profile) == OK, kind + " 폴더"): return
		var path := profile.path_join("catch.json")
		match kind:
			"empty": write_fixture(path, "")
			"broken":
				write_fixture(path, "{broken")
				write_fixture(LakePurse.path_for(path), "{")
				write_fixture(Position.path_for(path), "{")
			"partial":
				write_fixture(path, SAVED)
				write_fixture(path + ".tmp", '[{"id":')
			"backup":
				write_fixture(path + ".bak", SAVED)
				write_fixture(path + ".tmp", STAGED)
			"staged": write_fixture(path + ".tmp", STAGED)
		var original := FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
		await open_game(profile)
		if kind in ["partial", "backup"]:
			check(lake.records == JSON.parse_string(SAVED), kind + " 마지막 확정 기록만 복원")
		else:
			check(lake.catch_view().is_empty() and lake.f.purse.points == 0, kind + " 허위 기록·보상 없음")
		if kind in ["empty", "broken", "backup"]:
			check(not lake.journal.notice.is_empty(), kind + " 복구 안내")
		if kind == "broken":
			check(lake.f.purse.locked, "손상된 지갑 보호")
			check(lake.map_id == Maps.DEFAULT, "손상된 위치의 기본 낚시터")
		await close_game()
		if original.is_empty():
			check(not FileAccess.file_exists(path), kind + " 미확정 파일 유지")
		else:
			check(FileAccess.get_sha256(path) == original, kind + " 원본 보존")
