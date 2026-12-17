extends "res://habitats/solgae/SolgaeReleaseCard.gd"
## Same explicit release and no photo action as the exact Solgae card.
func _draw():
	if not visible or not game or game.pending.is_empty():
		return
	var x := size.x*0.5
	var id: int=int(game.pending.id)
	var row: Dictionary=game.f.catalog[id]
	var grade: int=SizeClass.of(id,game.pending.cm)
	var px := mini(42,roundi(size.x/9.0))
	label_at(x,49,"산빛 저수지  /  "+SizeClass.NAMES[grade],20,GOLD)
	label_at(x,105,row.name,px,Color.WHITE)
	label_at(x,size.y-153,"%.1f cm   /   %d g" % [game.pending.cm,game.pending.grams],26,Color.WHITE)
	label_at(x,size.y-113,"나중에 물굽이로 가려면 기록 없이 방생하세요." if note.is_empty() else note,17,ICE)
	option(release_rect(),"2   방생",hover==0,GOLD,20)
