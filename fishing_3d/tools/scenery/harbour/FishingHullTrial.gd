extends SceneTree
const H=preload("res://maps/photoreal/Harbour.gd")
const NewHull=preload("res://maps/photoreal/harbour/HarbourFishingHull.gd")
var checks:=0
var fails:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		fails+=1
		if fails<20:printerr(msg)
func key(p:Vector3)->String:return str(Vector3i((p*1.e5).round()))
func hull_check(boat:Node3D)->Dictionary:
	var edges:Dictionary={}
	var volume:=0.
	var triangles:=0
	var ymin:=INF;var ymax:=-INF
	for name:String in ["HullOuter","HullInner","HullSealedDeck","HullBowTransom"]:
		var n:=boat.get_node(name) as MeshInstance3D
		var mesh:Mesh=n.mesh
		var ar:=mesh.surface_get_arrays(0)
		var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
		var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
		var norms:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
		for i in range(0,ix.size(),3):
			var a:=v[ix[i]];var b:=v[ix[i+1]];var c:=v[ix[i+2]]
			var nrm:=(c-a).cross(b-a)
			ck(nrm.length_squared()>1.e-16,"hull degenerate")
			ck(nrm.dot(norms[ix[i]]+norms[ix[i+1]]+norms[ix[i+2]])>0.,"hull winding")
			if name=="HullSealedDeck":ck(nrm.y>0. and absf(a.y-.425)<.00001 and absf(b.y-.425)<.00001 and absf(c.y-.425)<.00001,"deck exact plane/winding")
			volume+=a.dot(c.cross(b))/6.
			triangles+=1
			for q:Vector3 in [a,b,c]:ymin=minf(ymin,q.y);ymax=maxf(ymax,q.y)
			for pair:Array in [[a,b],[b,c],[c,a]]:
				var x:=key(pair[0]);var y:=key(pair[1]);var k:=x+"|"+y if x<y else y+"|"+x
				edges[k]=edges.get(k,Vector2i.ZERO)+Vector2i(1,1 if x<y else -1)
	for e:Vector2i in edges.values():ck(e==Vector2i(2,0),"closed hull oriented edge")
	ck(volume>0.,"positive hull volume")
	return {"tris":triangles,"volume":volume,"edges":edges.size(),"ymin":ymin,"ymax":ymax}
func tris(n:Node)->int:
	var total:=0
	if n is MeshInstance3D and n.mesh!=null:
		for si in n.mesh.get_surface_count():
			var a:Array=n.mesh.surface_get_arrays(si)
			if a[Mesh.ARRAY_INDEX] is PackedInt32Array and not a[Mesh.ARRAY_INDEX].is_empty():total+=a[Mesh.ARRAY_INDEX].size()/3
			elif a[Mesh.ARRAY_VERTEX] is PackedVector3Array:total+=a[Mesh.ARRAY_VERTEX].size()/3
	for child in n.get_children():total+=tris(child)
	return total
func _initialize():run.call_deferred()
func run():
	var w=load("res://maps/MapCatalog.gd").create("estuary_breakwater")
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w._made=true;root.add_child(w);w.process_mode=Node.PROCESS_MODE_DISABLED
	w.scanned=true;w._learn_look()
	var rng:int=w._construction_rng.state
	var cols:int=w.find_children("*","CollisionObject3D",true,false).size()
	for seed_value:int in [70,71,72]:
		var lr:=RandomNumberGenerator.new();lr.seed=seed_value
		var long:=lr.randf_range(8.6,10.2);var beam:=long*.30;var st:=NewHull.style(seed_value)
		var b=H.boat(w,["2f5f9e","b23a2e","2f8a6e"][st],seed_value)
		var stats:=hull_check(b);var all:=tris(b)
		ck(b.get_meta("boat_loft_sections")==65,"65 loft sections")
		ck(b.position==Vector3.ZERO and b.rotation==Vector3.ZERO,"unchanged root pose")
		ck(b.get_node("HullOuter").material_override is ShaderMaterial,"scan hull shader assigned")
		ck(b.get_node("HullOuter").material_override.shader.resource_path.ends_with("HarbourFishingHullFinish.gdshader"),"existing exact boat scan wear")
		for label:String in ["WheelhouseRoof","WheelhouseGlazing","BridgeRadarAntennae","FishHoldHatch","FishingRollersBitts","FishingNetHeap","FishingRopeCoil","FishingRegistration_0","FishingRegistration_1"]:
			ck(b.has_node(label),"detail missing "+label)
		var fenders:=b.find_children("FishingTyreFender_*","MeshInstance3D",true,false)
		ck(fenders.size()==4,"original 4 tyre fenders")
		var hatch:=b.get_node("FishHoldHatch") as MeshInstance3D
		ck(absf(hatch.mesh.get_aabb().position.y-(.88+.22*.3+.03))<.0001,"actual lid bottom on existing step")
		# One decked boat is left at the quay; the four open ones beside it are 31k each.
		ck(all>=25000 and all<=43000,"per-boat 25–43k tris actual")
		print("BOAT R26 ",seed_value," style=",st," L=",long," B=",beam," hull=",stats," total tris=",all," labels=",b.get_node("FishingRegistration_0").text)
	ck(w._construction_rng.state==rng,"construction RNG unchanged")
	ck(w.find_children("*","CollisionObject3D",true,false).size()==cols,"collision count unchanged")
	print("FISHING HULL checks=",checks," errors=",fails)
	w.queue_free();await process_frame;quit(1 if fails else 0)
