extends RefCounted
## A single detached place; no Node/RID is touched by a worker thread.
## Plain scene containers can be split. Leave scripted subtrees, physics bodies,
## Viewports and engine-managed internal children to their normal destructor.
## Soft wall budget while the lake is between places. A single atomic native
## destructor, OS scheduling or a renderer flush can exceed it; measure peaks.
const BUDGET_US := 22000
var _nodes:Array[Node]=[]
var _visited:Array[bool]=[]
var slices:=0
var peak_us:=0
var work_us:=0

func begin(world:Node)->void:
	assert(not world.is_inside_tree())
	# Leave the map root valid until the very end, for teardown observers.
	_nodes.append(world)
	_visited.append(true)
	_push_children(world)

func _push_children(parent:Node)->void:
	# Snapshot once, not get_child(i) after every deletion; the latter can
	# rebuild the whole child index for each sibling of a large flat group.
	for child in parent.get_children():
		_nodes.append(child)
		_visited.append(false)

func step(budget_us:int=BUDGET_US)->bool:
	var start:=Time.get_ticks_usec()
	while not _nodes.is_empty():
		var n:Node=_nodes.back() if is_instance_valid(_nodes.back()) else null
		if n!=null and not _visited.back() and n.get_script()==null and n.get_class() in [&"Node3D",&"Node"] and n.get_child_count()>0:
			_visited[-1]=true
			_push_children(n)
		else:
			_nodes.pop_back()
			_visited.pop_back()
			if n!=null: n.free()
		if Time.get_ticks_usec()-start>=budget_us: break
	var used:=Time.get_ticks_usec()-start
	work_us+=used
	peak_us=maxi(peak_us,used)
	slices+=1
	return _nodes.is_empty()

func drain()->void:
	while not _nodes.is_empty(): step(1<<60)
