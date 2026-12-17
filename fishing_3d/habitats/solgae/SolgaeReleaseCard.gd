extends "res://CatchCard.gd"
## Here the only disposition is visibly nonpersistent release. Old photo and
## storage hitboxes are not drawn or dispatched by this card.

func release_rect() -> Rect2:
	return Rect2(size.x*0.5-103.0,size.y-91.0,206.0,53.0)

static func _mass_text(grams: int) -> String:
	return "%.2f kg" % (float(grams)/1000.0) if grams>=1000 else "%d g" % grams

func _draw():
	if not visible or not game or game.pending.is_empty():
		return
	var x := size.x*0.5
	var id: int=int(game.pending.id)
	var row: Dictionary=game.f.catalog[id]
	var grade: int=SizeClass.of(id,game.pending.cm)
	var px := mini(42,roundi(size.x/9.0))
	label_at(x,49,"솔개 물굽이  /  "+SizeClass.NAMES[grade],20,GOLD)
	label_at(x,105,row.name,px,Color.WHITE)
	label_at(x,size.y-153,"%.1f cm   /   %s" % [game.pending.cm,_mass_text(int(game.pending.grams))],26,Color.WHITE)
	label_at(x,size.y-113,"기록이나 포인트 없이 물굽이로 돌려보내요." if note.is_empty() else note,17,ICE)
	option(release_rect(),"2   방생",hover==0,GOLD,20)

func handle(e):
	if busy:
		return
	if (e is InputEventKey and e.pressed and not e.echo and e.physical_keycode==KEY_2
		and not (e.ctrl_pressed or e.alt_pressed or e.meta_pressed or e.shift_pressed)):
		game.decide("release")
		return
	if e is InputEventMouseMotion:
		hover=0 if release_rect().has_point(e.position) else -1
		if dragging:
			game.landing.angle.x+=e.relative.x*0.009
			game.landing.angle.y=clampf(game.landing.angle.y+e.relative.y*0.008,-1.4,1.4)
		queue_redraw()
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed and not e.is_canceled() and e.device!=InputEvent.DEVICE_ID_EMULATION and release_rect().has_point(e.position):
			dragging=false
			game.decide("release")
		else:
			dragging=e.pressed and not e.is_canceled()

func photo():
	# Deliberately no photo-write path in this alternative scene.
	return
