extends SceneTree
## CI: (?m)^COVER_RUN_TRIAL: [1-9]\d* checks, 0 failures$
## Pure drowned-forest numbers (amazon_blackwater.md 4.4): the three species
## and BIG/TROPHY sizes, cover_near within 6 m, the 3 s window, first 1.2 s
## grace, slack under 60 for 1.0 s (counted, not necessarily in one go), the
## 78 assist ceiling with no strain, and default off on maps without cover.
const CoverRun := preload("res://scripts/fishing/CoverRun.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const DT := 1.0 / 60.0

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("COVER_RUN_FAIL: " + name)


func _run() -> void:
	var run := CoverRun.new()
	_check(CoverRun.COVER_M == 6.0 and CoverRun.WINDOW == 3.0 and CoverRun.GRACE == 1.2 and CoverRun.LOOSE_BELOW == 60.0 and CoverRun.LOCK_S == 1.0 and CoverRun.ASSIST_CEILING == 78.0, "the spec numbers 6, 3, 1.2, 60, 1.0, 78")
	_check(CoverRun.SPECIES == ["peacock_bass", "redtail_catfish", "aimara"], "only the peacock bass, redtail catfish and aimara dive")
	_check(SizeClass.BIG == 2 and SizeClass.TROPHY == 3, "big and trophy size ranks")

	# Off by default and for every other map, species, size or distance.
	_check(not run.begin(false, "peacock_bass", SizeClass.TROPHY, 1.0), "a map without cover_near stays off")
	for id in ["redtail_catfish", "aimara"]:
		_check(run.begin(true, id, SizeClass.BIG, 6.0), "%s at BIG exactly 6 m arms" % id)
	_check(run.begin(true, "peacock_bass", SizeClass.TROPHY, 6.0 + CoverRun.EDGE * 2.0) == false, "past 6 m does not arm")
	_check(not run.begin(true, "peacock_bass", SizeClass.ADULT, 1.0), "an adult is not big enough")
	_check(not run.begin(true, "red_piranha", SizeClass.TROPHY, 1.0) and not run.begin(true, "tambaqui", SizeClass.TROPHY, 1.0), "other species do not dive")
	_check(run.begin(true, "peacock_bass", SizeClass.BIG, 4.0, Vector3(3, 5, 4)), "a big peacock inside 6 m arms")
	_check(is_equal_approx(run.pull.x, .6) and is_equal_approx(run.pull.y, 0.0) and is_equal_approx(run.pull.z, .8), "the pull is unit and horizontal")
	_check(run.active and run.in_grace() and is_equal_approx(run.window_left(), 3.0), "the window starts in grace with 3 s left")

	# Grace: 1.2 s of tension 50 adds no slack; a full 1.0 s under 60 after it
	# parts the leader at about 2.2 s.
	var t := 0.0
	var early := false
	while t < 2.18:
		early = run.tick(DT, 50.0) or early
		t += DT
	_check(not early and not run.snapped and run.loose < .99, "no part before 2.2 s: loose %.3f" % run.loose)
	var part_at := -1.0
	for i in 30:
		var hit := run.tick(DT, 50.0)
		t += DT
		if hit:
			part_at = t
			break
	_check(run.snapped and part_at >= 2.15 and part_at <= 2.30, "tension 50 parts the leader near 2.2 s: %.3f s" % part_at)
	_check(not run.active and not run.tick(1.0, 20.0), "a snapped run stays snapped and stops ticking")

	# Slack time is counted across the lock window, not only in one stretch.
	run.begin(true, "peacock_bass", SizeClass.TROPHY, 2.0)
	run.tick(1.2, 50.0) # grace, slack ignored
	run.tick(.5, 50.0)  # 0.5 counted
	run.tick(.5, 70.0)  # tight, no addition
	_check(is_equal_approx(run.loose, .5), "tight time adds no slack: %.2f" % run.loose)
	run.tick(.25, 59.9) # more counted
	run.tick(.25, 60.0) # exactly 60 is not under 60
	_check(is_equal_approx(run.loose, .75), "exactly 60 is not slack: %.2f" % run.loose)
	_check(not run.tick(.26, 59.0) or run.snapped, "the next slack reaches the lock")
	_check(run.snapped, "1.0 s of counted slack parts the leader")

	# Tension above 60 for the whole 3 s survives and closes the window.
	run.begin(true, "aimara", SizeClass.TROPHY, 1.0)
	var snapped := false
	for i in 181:
		snapped = run.tick(DT, 80.0) or snapped
	_check(not snapped and run.survived() and not run.active and is_equal_approx(run.elapsed, 3.0), "tension 80 survives the 3 s window")
	_check(not run.tick(DT, 20.0), "after the window the forest no longer snaps")

	run.begin(true, "aimara", SizeClass.TROPHY, 1.0)
	for i in 180:
		run.tick(DT, 60.0)
	_check(run.survived() and is_equal_approx(run.loose, 0.0), "tension 60 is not loose for the whole window")

	# The auto assist ceiling is 78 during the window and strain is frozen;
	# manual mode and the time after the window keep their own ceiling.
	run.begin(true, "redtail_catfish", SizeClass.BIG, 1.0)
	_check(is_equal_approx(run.assist(96.0, true), 78.0) and is_equal_approx(run.assist(70.0, true), 70.0), "assisted tension is capped at 78 while the window runs")
	_check(is_equal_approx(run.assist(96.0, false), 96.0), "manual mode is not capped")
	_check(run.freezes_strain(true) and not run.freezes_strain(false), "assisted strain is frozen in the window only")
	for i in 180:
		run.tick(DT, 80.0)
	_check(is_equal_approx(run.assist(96.0, true), 96.0) and not run.freezes_strain(true), "after 3 s the ordinary ceiling and strain return")

	# A reset forgets an old run before the next hook-set.
	run.reset()
	_check(not run.active and not run.snapped and run.elapsed == 0.0 and run.loose == 0.0 and run.distance == INF and run.pull == Vector3.ZERO, "reset clears the run")
	print("COVER_RUN_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
