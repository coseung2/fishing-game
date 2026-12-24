extends SceneTree
const Turtle=preload("res://maps/photoreal/CasimbuTurtleBody.gd")
var checks:=0
var failures:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("TURTLE_CONTACT_FAIL ",msg)
func _initialize()->void:
	run.call_deferred()
func run()->void:
	var w=load("res://maps/CasimbuRiffle.gd").new()
	w.place_id="casimbu_riffle";w.scanned=true;w.enable_private_construction_rng();w.make()
	var turtles:Array=w.get("_turtles")
	var support:PackedVector3Array=w.get("_turtle_support")
	ck(turtles.size()==3,"original turtle count");ck(support.size()>0,"actual rock tris")
	var spots:=[Vector3(-.55,0,-.25),Vector3(.05,.08,.15),Vector3(.65,-.02,-.1)]
	var results:=[]
	for i in turtles.size():
		var tt:Dictionary=turtles[i]
		var n:Node3D=tt.node
		var expected:Vector3=Vector3(11,.3,-16)+spots[i]
		ck(n.position.distance_to(expected)<.0001,"original root position %d"%i)
		ck(Vector3(tt.home).distance_to(expected)<.0001,"original home %d"%i)
		ck(tt.slide==-1. and tt.away==0. and tt.next>=25. and tt.next<=70.,"original timing %d"%i)
		var body:Node3D=n.get_node("CasimbuTracajaBody")
		var pl:MeshInstance3D=body.get_node("plastron")
		var p:PackedVector3Array=pl.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var min_gap:=INF;var max_gap:=-INF;var hits:=0;var gaps:Array[float]=[]
		for v in p:
			if v.y>.011:continue
			var q:=n.transform*(body.transform*v)
			var h:=Turtle.height_at(support,q.x,q.z)
			if is_finite(h):
				var gap:=q.y-h
				min_gap=minf(min_gap,gap);max_gap=maxf(max_gap,gap);hits+=1;gaps.append(gap)
		ck(hits>0,"belly rock contacts %d"%i)
		ck(min_gap>=-.0001 and min_gap<=.005,"belly seated %d: %f"%[i,min_gap])
		for name in ["head_neck","fore_left","fore_right","hind_left","hind_right","tail"]:ck(body.has_node(name),"actual component "+name)
		gaps.sort()
		var median:float=gaps[gaps.size()/2] if not gaps.is_empty() else INF
		var legs:={}
		for child:MeshInstance3D in body.get_children():
			if not str(child.name).begins_with("fore_") and not str(child.name).begins_with("hind_"):continue
			var a:=child.mesh.surface_get_arrays(0)
			var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var indexes:PackedInt32Array=a[Mesh.ARRAY_INDEX]
			var volume:=0.
			for j in range(0,indexes.size(),3):
				volume-=vertices[indexes[j]].dot(vertices[indexes[j+1]].cross(vertices[indexes[j+2]]))/6.
			ck(volume>0.,"dynamic leg positive volume")
			var foot_gap:=INF;var all_gap:=INF;var foot_hits:=0
			for v in vertices:
				var q:=n.transform*(body.transform*v)
				var h:=Turtle.height_at(support,q.x,q.z)
				if is_finite(h):
					all_gap=minf(all_gap,q.y-h)
					if absf(v.x)>.127-float(body.get_meta("rock_fit").legs.get(str(child.name),{}).get("tuck",0.)):
						foot_gap=minf(foot_gap,q.y-h);foot_hits+=1
			legs[str(child.name)]={"min_gap":all_gap,"foot_gap":foot_gap,"foot_hits":foot_hits,"volume":volume}
			ck(all_gap>=-.003,"dynamic leg no major penetration")
		results.append({"home":str(n.position),"yaw":n.rotation.y,"belly_offset":body.position.y,"hits":hits,"min_gap":min_gap,"median_gap":median,"max_gap":max_gap,"fit":body.get_meta("rock_fit"),"legs":legs})
	var tt:Dictionary=turtles[0];var n:Node3D=tt.node;var yaw:=n.rotation.y
	tt.slide=0.;w._turtle(.3)
	var expected:Vector3=tt.home+Vector3(-sin(yaw),0,-cos(yaw))*.25*.9+Vector3(0,-.25*.25*.55,0)
	ck(n.position.distance_to(expected)<.0001,"original slide position")
	ck(absf(n.rotation.x+.125)<.0001,"original slide pitch")
	ck(absf(tt.slide-.3)<.0001,"original slide timing")
	print("TURTLE_CONTACT_TRIAL checks=",checks," failures=",failures)
	print("TURTLE_CONTACT_JSON ",JSON.stringify({"checks":checks,"failures":failures,"support_triangles":support.size()/3,"turtles":results}))
	w.free();quit(1 if failures else 0)
