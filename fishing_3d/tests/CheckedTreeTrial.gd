extends "res://tools/CheckedTree.gd"
## CI: (?m)^CheckedTreeTrial: 3 checks, 0 failures$


func _initialize() -> void:
	run.call_deferred()


func broken() -> void:
	var empty := []
	print(empty[1])


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--inject"):
		var mode := args[-1]
		if mode == "thread":
			var worker := Thread.new()
			worker.start(broken)
			worker.wait_to_finish()
		else:
			if mode == "next":
				await process_frame
			var frame := Engine.get_process_frames()
			broken()
			if mode == "next":
				await process_frame
				if Engine.get_process_frames() <= frame:
					quit(2)
					return
		print("quit(0) ", mode)
		quit(0)
		return

	# 자식이 실제로 오류 지점과 성공 종료 호출을 모두 거쳤는지 확인한다.
	var failures := 0
	for mode in ["same", "next", "thread"]:
		var output := []
		var code := OS.execute(OS.get_executable_path(), [
			"--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://tests/CheckedTreeTrial.gd", "--", "--inject", mode
		], output, true)
		var log := "".join(output)
		if code != 1 or not log.contains("SCRIPT ERROR") or not log.contains("quit(0) " + mode):
			printerr(mode, " 종료 코드 ", code, " ", log)
			failures += 1
	print("CheckedTreeTrial: 3 checks, ", failures, " failures")
	quit(1 if failures else 0)
