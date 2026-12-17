extends SceneTree
## CI: (?m)^Pointer UX: 19 checks, 0 failures$
## Lake-level regression without browser lock assumptions. Browser checks separately
## prove trusted re-lock, sandbox denial, and real touch events.
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func click(down: bool, xy: Vector2, source: int = 0) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index= MOUSE_BUTTON_LEFT
	event.pressed=down
	event.position=xy
	event.device=source
	return event

func move(xy: Vector2, dx: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position=xy
	event.relative=dx
	return event

func bite(lake) -> void:
	lake.f.index=4
	lake.f.phase='bite'
	lake.f.timer=0.
	lake.f.power=.5
	lake.f.start=lake.p.eye.global_position
	lake.f.target=lake.f.start-lake.p.basis.z*20.
	lake.f.bob=lake.f.target

func run() -> void:
	var lake=load('res://Lake.tscn').instantiate()
	lake.save_path='user://input-ux-trial-%d.json' % Time.get_ticks_usec()
	root.add_child(lake)
	await process_frame
	check('톡 눌러 떼고' in lake.hint.text,'Intro teaches unlocked tap then hold')
	lake.menu('play')
	check(lake.bite_pointer_hint()=='지금 눌러 감기','Locked bite keeps press-and-hold cue')
	lake.pointer.mode='drag'
	var center:=Vector2(615,340)
	# Offer the Web-only button on native, then use the real Tab and world routes.
	# No intervening frame: hiding the control while held must not be required.
	lake.pointer_relock.show()
	var tab:=InputEventKey.new()
	tab.keycode=KEY_TAB
	tab.pressed=true
	lake._input(tab)
	check(lake.pointer_relock.has_focus(),'Tab explicitly focuses the offered re-lock button')
	var offset:=Vector2(32,10)
	lake._input(click(true,center))
	lake._input(move(center+offset,offset))
	lake._input(click(false,center+offset))
	check(not lake.pointer_relock.has_focus() and lake.f.phase=='idle' and not lake.f.held,'A same-frame look drag returns focus without casting')
	lake._input(tab)
	check(lake.pointer_relock.has_focus(),'Tab can intentionally choose re-lock again')
	var zoom:=click(true,center)
	zoom.button_index=MOUSE_BUTTON_RIGHT
	lake._input(zoom)
	check(lake.p.zoom and not lake.pointer_relock.has_focus(),'Zoom returns focus even when the button stays visible')
	zoom.pressed=false
	lake._input(zoom)
	lake.pointer_relock.hide()
	bite(lake)
	check('톡 눌러 떼고' in lake.bite_pointer_hint(),'Unlocked bite explains the two gestures')
	lake._input(click(true,center))
	check(lake.f.phase=='bite' and not lake.f.held,'Unlocked down is only intent, not a hook')
	check(lake.bite_pointer_hint()=='지금 떼서 챔질','Stationary down gives the immediate release prompt')
	lake._input(move(center+Vector2(32,10),Vector2(32,10)))
	check(lake.pointer.dragging,'World look drag recognized above the existing threshold')
	check(lake.bite_pointer_hint()!='지금 떼서 챔질','Look drag no longer displays the release-to-hook prompt')
	lake._input(click(false,center+Vector2(32,10)))
	check(lake.f.phase=='bite' and not lake.f.held,'A drag never hooks as it releases')
	lake._input(click(true,center))
	lake._input(click(false,center))
	check(lake.f.phase=='fight' and not lake.f.held,'Stationary tap hooks without leaving the reel held')
	lake._input(click(true,center))
	check(lake.f.held,'Second deliberate press reels')
	lake._input(click(false,center))
	check(not lake.f.held,'Reel releases normally')
	lake.f.cancel()
	lake._show_pointer_help(true)
	check(lake.pointer_help.visible and '고정되지 않았어요' in lake.pointer_help.text,'Fallback shows a neutral temporary explanation')
	lake._pointer_help_until=0
	lake._refresh_pointer_ui()
	check(not lake.pointer_help.visible,'Long mode guidance does not remain on screen')
	lake.menu('play')
	bite(lake)
	lake._input(click(true,center,InputEvent.DEVICE_ID_EMULATION))
	check(lake.f.phase=='bite' and lake.bite_pointer_hint()=='지금 떼서 챔질','Emulated touch uses the safe release cue, even on desktop')
	lake._input(click(false,center,InputEvent.DEVICE_ID_EMULATION))
	check(lake.f.phase=='fight','Stationary touch release hooks')
	print('Pointer UX: %d checks, %d failures' % [checks,failures])
	quit(0 if failures==0 else 1)
