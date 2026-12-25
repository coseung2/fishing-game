extends SceneTree
## Actual Walker capsule move_and_slide, not keyboard input. Gate 0/first reachable
## field entrance, both directions, at the original wall centre line.
const Walker=preload("res://Walker.gd")
func _initialize()->void: run.call_deferred()
func floor_at(space:PhysicsDirectSpaceState3D,x:float,z:float,exclude:Array[RID])->Dictionary:
	var q=PhysicsRayQueryParameters3D.create(Vector3(x,20,z),Vector3(x,-2,z))
	q.exclude=exclude
	return space.intersect_ray(q)
func run()->void:
	var fail:=0
	for scanned:bool in [false,true]:
		var map=load("res://maps/MapCatalog.gd").create("jeju_rocks")
		map.scanned=scanned
		root.add_child(map)
		var w=Walker.new()
		root.add_child(w)
		await physics_frame
		await physics_frame
		var space:PhysicsDirectSpaceState3D=map.get_world_3d().direct_space_state
		var x:=1.5
		var z:float=map._wall_z(0,x)
		for dir in [1.,-1.]:
			var from:Vector3=Vector3(x,0,z-3.*dir)
			var to:Vector3=Vector3(x,0,z+3.*dir)
			var hit:=floor_at(space,from.x,from.z,[w.get_rid()])
			if hit.is_empty():
				fail+=1; printerr("GATE_FAIL: no support ",scanned," ",dir); continue
			from.y=hit.position.y
			w.position=from
			w.velocity=Vector3.ZERO
			var ok:=false
			for i in 420:
				await physics_frame
				var delta:Vector3=Vector3(to.x-w.position.x,0,to.z-w.position.z)
				if delta.length()<.17 and w.is_on_floor():
					ok=true
					break
				var v:=delta.normalized()*minf(3.1,delta.length()*60.)
				w.velocity.x=v.x
				w.velocity.z=v.z
				w.velocity.y-=14./60.
				w.move_and_slide()
			print("GATE tier=",scanned," dir=",dir," start=",from," end=",w.position," target=",to," ok=",ok)
			if not ok:fail+=1
		w.queue_free()
		map.queue_free()
		await process_frame
	print("JEJU_GATE checks=4 failures=",fail)
	quit(1 if fail else 0)
