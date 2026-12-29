extends 'res://maps/photoreal/ScanDress.gd'
## The kite bend's dressing: everything is rolled as for any place, and then the
## bushes and saplings the place wants out of the way (SolgaeBend.bush_ok, its
## trodden ways and the first sight of the kites' tree) are not set down, so
## the rest stands where it did.


func _grow(poses: Dictionary, stand: FastNoiseLite, own_rows: Dictionary) -> void:
	# What is already there are the trees on the place's own spots.
	var had := {}
	for id: String in poses: had[id] = poses[id].size()
	super(poses, stand, own_rows)
	for id: String in poses:
		var kept: Array = poses[id].slice(0, had[id])
		for t: Transform3D in poses[id].slice(had[id]):
			if place.bush_ok(t.origin.x, t.origin.z, .3 * t.basis.x.length()): kept.append(t)
		poses[id] = kept


func _plant_feet() -> void:
	_clear_shrubs()
	super()


func _spread(id: String, poses: Array, near: float, far: float, shade := false, hard := 0.0) -> void:
	if id == 'shrub':
		_clear_shrubs()
		poses = _sets.shrub
	super(id, poses, near, far, shade, hard)


func _clear_shrubs() -> void:
	_sets.shrub = _sets.shrub.filter(func(t: Transform3D) -> bool: return place.bush_ok(t.origin.x, t.origin.z, .8 * t.basis.x.length()))
