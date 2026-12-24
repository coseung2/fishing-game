extends SceneTree
## Headless actual collider/Walker access check. Render through look.ps1.
const VIEW_FILE="res://tools/scenery/look/views/casimbu_riffle.json"
const Walker=preload("res://Walker.gd")
var checks:=0
var failures:=0
func _initialize(): run.call_deferred()
func check(ok:bool,msg:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("VIEW_FAIL ",msg)

func floor_at(space:PhysicsDirectSpaceState3D, x:float,z:float,exclude:Array[RID])->Dictionary:
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(x,10,z),Vector3(x,-1,z))
	ray.exclude=exclude
	return space.intersect_ray(ray)
func walk_to(w:CharacterBody3D, target:Vector3, budget:int)->bool:
	for i in budget:
		await physics_frame
		var delta:=Vector3(target.x-w.position.x,0,target.z-w.position.z)
		if delta.length()<.20 and w.is_on_floor(): return true
		var direction:=delta.normalized()
		w.velocity.x=direction.x*minf(3.1,delta.length()*60)
		w.velocity.z=direction.z*minf(3.1,delta.length()*60)
		w.velocity.y-=14.0/60.0
		w.move_and_slide()
		if w.position.y<-.05: return false
	return false

func run():
	var views:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(VIEW_FILE))
	for scanned:bool in [false,true]:
		var map=load("res://maps/MapCatalog.gd").create("casimbu_riffle")
		map.scanned=scanned
		root.add_child(map)
		var w=Walker.new()
		root.add_child(w)
		var space:PhysicsDirectSpaceState3D=map.get_world_3d().direct_space_state
		await physics_frame
		await physics_frame
		for id:String in views:
			var v:Array=views[id]
			var p:=Vector3(v[0][0],v[0][1]-1.62,v[0][2])
			if v.size()>2: p.y=map.drawn_height(p.x,p.z)
			var hit:Dictionary=floor_at(space,p.x,p.z,[w.get_rid()])
			check(not hit.is_empty() and absf(hit.position.y-p.y)<.08, id+" real floor "+str(scanned)+" "+str(hit.get("position")))
			if hit.is_empty(): continue
			w.position=map.spawn().position
			w.velocity=Vector3.ZERO
			for i in 24:
				await physics_frame
				w.velocity.y-=14.0/60.0
				w.move_and_slide()
			var accessible:=true
			# Route off the slab eastward then along the dry bank. Only direct
			# route for other shelf points; no teleporting along the route.
			if absf(p.z)>3 or p.x>20:
				if not await walk_to(w,Vector3(20.1,0,0),240): accessible=false
				var sgn:=signf(p.z)
				if accessible:
					var upto:=absf(p.z)
					for i in range(1,int(ceil(upto/2.0))+1):
						var z:=sgn*minf(i*2.0,upto)
						var x:float=map.cx(z)+map.hw(z)+2.7
						if not await walk_to(w,Vector3(x,0,z),240):
							accessible=false
							break
			if accessible: accessible=await walk_to(w,p,240)
			check(accessible,id+" real Walker "+str(scanned)+" end "+str(w.position))
			print("VIEW ",scanned," ",id," ",hit.get("position")," ",accessible)
		root.remove_child(w)
		w.queue_free()
		root.remove_child(map)
		map.queue_free()
		await process_frame
	print("VIEWS ",checks," FAIL ",failures)
	quit(1 if failures else 0)
