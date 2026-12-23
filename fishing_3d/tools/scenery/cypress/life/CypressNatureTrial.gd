extends SceneTree
## Actual 24d748d6 Cypress height, trunk and deck blockers + common shoal simulation.
## Dummy builds both LODs for geometry checks; it cannot grant a photoreal or GPU pass.
const Cypress:=preload("res://maps/CypressBayou.gd")
const H:=preload("res://maps/photoreal/CypressLife.gd")
var passed:=0
var failed:=0

func _initialize() -> void: call_deferred("run")
func ck(v:bool, reason:String) -> void:
	if v: passed+=1
	else: failed+=1; printerr("CYPRESS_NATURE_FAIL: ",reason)

# Each anatomical loft is a closed shell. Foot and toes correctly *touch*;
# joining all shells by rounded world-space vertex would conflate four edges.
func loft_topology(v:PackedVector3Array,ids:PackedInt32Array,span:int,count:int)->Vector3:
	var edges:={}; var volume:=0.
	for i in range(span,span+count*3,3):
		var a:=v[ids[i]];var b:=v[ids[i+1]];var c:=v[ids[i+2]]
		volume-=a.dot(b.cross(c))/6.0 # Godot: clockwise seen from outside
		for pair:Array in [[a,b],[b,c],[c,a]]:
			var x:String=str(Vector3i((pair[0]*1e6).round()));var y:String=str(Vector3i((pair[1]*1e6).round()))
			var key:=(x+"/"+y) if x<y else (y+"/"+x);var record:Vector2i=edges.get(key,Vector2i.ZERO)
			record.x+=1;record.y+=1 if x<y else -1;edges[key]=record
	var open:=0;var disagreed:=0
	for edge:Vector2i in edges.values():
		if edge.x!=2:open+=1
		if edge.y!=0:disagreed+=1
	return Vector3(open,disagreed,volume)

func run() -> void:
	var w:=Cypress.new()
	w.scanned=true
	w.place_id="cypress_bayou"
	w.make()
	var life=w.get_node_or_null("CypressLife")
	if life==null: printerr("Missing CypressLife"); w.free(); quit(1); return
	ck(life._shoals.size()==2,"both shoals have verified homes")
	var total:=0; var through:=0
	for school:Dictionary in life._shoals:
		total+=int(school.nodes[0].multimesh.instance_count)
		ck(school.nodes.size()==2 and school.nodes[0].layers==2 and school.nodes[1].layers==2,"two actual fry LODs outside mirror")
		for i in school.path.size():
			for t:float in [0.,.33,.66]:
				var p:Vector3=school.path[i].lerp(school.path[(i+1)%school.path.size()],t)
				if w.drawn_height(p.x,p.z)>=p.y-.15 or w.cast_blocked(p): through+=1
		ck(school.nodes[0].position==school.at,"no first-frame flash at origin")
		life.startle(school.at,.82)
		ck(school.fear>.88,"stock bound splash response")
	ck(total==12 and through==0,"small sunfish shoals placed beneath water and clear of cast obstructions")
	ck(w.last_rise.is_empty() and w.rise_every==10.0 and w.jump_share==.28,"no invented game rise")
	var body: ArrayMesh=life.eg.multimesh.mesh
	var arr:=body.surface_get_arrays(0)
	var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
	var ids:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
	var deg:=0;var reversed:=0
	for i in range(0,ids.size(),3):
		var a:=ids[i]; var b:=ids[i+1]; var c:=ids[i+2]
		var cross:Vector3=(v[b]-v[a]).cross(v[c]-v[a])
		if cross.length_squared()<1e-16: deg+=1
		if cross.dot(n[a]+n[b]+n[c])>1e-8:reversed+=1
	var counts:=[120,96,72,48]
	for side in 2:
		counts.append(100)
		for finger in 7:counts.append(36)
		counts.append(36)
		for toe in 3:counts.append(16)
	var at:=0;var bad_edges:=0;var nonpositive:=0;var volume_m3:=0.
	for tris:int in counts:
		var result:=loft_topology(v,ids,at,tris)
		bad_edges+=int(result.x+result.y)
		if result.z<=0:nonpositive+=1
		volume_m3+=result.z;at+=tris*3
	ck(at==ids.size() and bad_edges==0 and nonpositive==0,"all 28 anatomical lofts closed, counter-directed shared edges, positive individual volumes")
	print("CYPRESS_EGRET_TOPOLOGY parts=",counts.size()," triangles=",at/3," bad_edges=",bad_edges," nonpositive=",nonpositive," total_m3=",volume_m3)
	var box:=body.get_aabb()
	ck(ids.size()>1500 and deg==0 and reversed==0,"3D egret zero degenerate/inward triangles %d/%d"%[deg,reversed])
	ck(box.size.x>1.38 and box.size.x<1.46 and box.size.y>.14 and box.size.z>1.02 and box.size.z<1.10,"metric 3D silhouette")
	ck(arr[Mesh.ARRAY_COLOR].size()==v.size() and arr[Mesh.ARRAY_TEX_UV].size()==v.size(),"vertex plumage colour, material grain UV and surface normals")
	ck(not life.eg.material_override.shader.code.contains("cull_disabled"),"backface-culling enabled")
	ck(w._flocks[0].birds.size()==3 and w._flocks[0].size==1.0 and life.flights.size()==3,"use original flight guides")
	ck(H.fireflies_at(1080,"clear")==0.0 and H.fireflies_at(1185,"clear")==0.0,"daylight and bright start of night remain dark")
	ck(H.fireflies_at(1250,"clear")>.99 and H.fireflies_at(1250,"rain")==0.0 and H.fireflies_at(50,"clear")==0.0,"limited early night, not rain or all night")
	ck(H.call_gap(0,"day","clear")==0 and H.call_gap(0,"dusk","clear")>0 and H.call_gap(0,"night","clear")<H.call_gap(0,"dusk","clear"),"frog waits for dusk, more active at night")
	ck(H.call_gap(1,"dusk","clear")>0 and H.call_gap(1,"night","clear")==0 and H.call_gap(1,"day","rain")==0,"egret is not a permanent backing track")
	ck(H.insect_db("day","clear")< -79 and H.insect_db("night","clear")>H.insect_db("dusk","clear") and H.insect_db("night","rain")<H.insect_db("night","clear"),"separate katydid night/weather gain")
	var p:Vector3=life.flashes[0].position
	ck(absf(w.shore(p.x,p.z))<1.6 and p.z>28,"first fireflies anchored on real marsh, not open water")
	p=life.flashes[1].position
	ck(absf(w.shore(p.x,p.z))<1.6 and p.x>12,"other patch away from lamps")
	for vname in ["open_water","piles","katydids","egret_pass","bullfrog_1","bullfrog_2"]:
		var a=load(H.DIR_HERE+vname+".ogg")
		ck(a!=null and a.get_length()>.8 and a.loop==(vname in ["open_water","piles","katydids"]),"loop policy for "+vname)
	print("CYPRESS_NATURE: ",passed," passed, ",failed," failed. Egret ",ids.size()/3," tris, ",box.size," m; ",total," fry; obstructions ",through)
	w.free()
	quit(0 if failed==0 else 1)
