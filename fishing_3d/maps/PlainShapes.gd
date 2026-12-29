extends RefCounted
## The arrays of plain boxes and balls that props and rocks are shaped from.
## Asking a BoxMesh for them reads it back from the renderer, and a place that
## is built behind the travel picture then waits a drawn frame or more, a
## quarter of a second at worst, for every single one. Each is read once and
## kept: a few kilobytes that never change.
static var _kept := {}
static var _lock := Mutex.new() # The builder's thread and the game's both ask.


static func box(size: Vector3, parts: int) -> Array:
	return _of([size, parts], func() -> PrimitiveMesh:
		var src := BoxMesh.new()
		src.size = size
		src.subdivide_width = parts
		src.subdivide_height = parts
		src.subdivide_depth = parts
		return src)


## A ball one metre across.
static func ball(segments: int, rings: int) -> Array:
	return _of([segments, rings], func() -> PrimitiveMesh:
		var src := SphereMesh.new()
		src.radius = .5
		src.height = 1.0
		src.radial_segments = segments
		src.rings = rings
		return src)


## The caller's own list: what it puts in it, or changes, stays out of here.
static func _of(key: Array, make: Callable) -> Array:
	_lock.lock()
	var arrays: Array = _kept.get(key, [])
	_lock.unlock()
	if arrays.is_empty():
		arrays = make.call().get_mesh_arrays()
		_lock.lock()
		_kept[key] = arrays
		_lock.unlock()
	# Packed arrays are shared, not copied, when a list is: each is copied here.
	return arrays.map(func(part: Variant) -> Variant: return part.duplicate() if part != null else null)
