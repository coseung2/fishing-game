extends SceneTree
## The A/B prints the immutable game/visit signature; it does not certify looks.
const A=preload("res://maps/AmazonBlackwater.gd")
const H=preload("res://maps/photoreal/AmazonLife.gd")
const B=preload("res://assets/photoreal/amazon_blackwater/life/NegroBirds.gd")
var success:=0
var failed:=0

func ck(x:bool,msg:String)->void:
	if x: success+=1
	else: failed+=1;printerr("AMAZON_LIFE_FAIL ",msg)

func _initialize()->void:call_deferred("run")

func tag(p:Vector3)->String: return "%d:%d:%d"%[roundi(p.x*1e6),roundi(p.y*1e6),roundi(p.z*1e6)]

func topology(m:ArrayMesh,name:String)->void:
	var q:=m.surface_get_arrays(0)
	var vs:PackedVector3Array=q[Mesh.ARRAY_VERTEX]
	var ns:PackedVector3Array=q[Mesh.ARRAY_NORMAL]
	var ids:PackedInt32Array=q[Mesh.ARRAY_INDEX]
	var deg:=0;var bad:=0;var volume:=0.;var edges:={};var links:={};var volume_at:={}
	for i in range(0,ids.size(),3):
		var a:=ids[i];var b:=ids[i+1];var c:=ids[i+2]
		var cross:=(vs[b]-vs[a]).cross(vs[c]-vs[a])
		if cross.length_squared()<1e-17:deg+=1
		if cross.dot(ns[a]+ns[b]+ns[c])>1e-9:bad+=1
		var delta:=-vs[a].dot(vs[b].cross(vs[c]))/6.
		volume+=delta
		for pair:Array in [[a,b],[b,c],[c,a]]:
			var x:=tag(vs[pair[0]]);var y:=tag(vs[pair[1]])
			var key:=(x+"/"+y) if x<y else (y+"/"+x)
			var e:Vector2i=edges.get(key,Vector2i.ZERO)
			e.x+=1;e.y+=1 if x<y else -1;edges[key]=e
			if not links.has(x):links[x]=[]
			if not links.has(y):links[y]=[]
			links[x].append(y);links[y].append(x)
		var k:=tag(vs[a]);volume_at[k]=float(volume_at.get(k,0.))+delta
	var open:=0;var inconsistent:=0
	for e:Vector2i in edges.values():
		if e.x!=2:open+=1
		if e.y!=0:inconsistent+=1
	var visited:={};var components:=0;var negative:=0;var smallest:=INF
	for k:String in links:
		if visited.has(k):continue
		var queue:=[k];visited[k]=true;var component_volume:=0.
		while not queue.is_empty():
			var n:String=queue.pop_back();component_volume+=float(volume_at.get(n,0.))
			for next:String in links[n]:
				if not visited.has(next):
					visited[next]=true;queue.append(next)
		components+=1;smallest=minf(smallest,component_volume)
		if component_volume<=0.:negative+=1
	ck(deg==0 and bad==0 and open==0 and inconsistent==0,name+" no degenerate/inward/open/conflicting edges")
	ck(components>12 and negative==0 and volume>0.,name+" *each* independent closed component has positive volume")
	ck(q[Mesh.ARRAY_COLOR].size()==vs.size() and q[Mesh.ARRAY_TEX_UV].size()==vs.size(),"real per-vertex feather marks and lighting")
	print("AMAZON_MESH ",name," tris=",ids.size()/3," volume_m3=",volume," independent_parts=",components," smallest=",smallest," deg=",deg," reversed=",bad," open=",open," inconsistent=",inconsistent," box_m=",m.get_aabb().size)
	m=null

func signature(w)->Dictionary:
	var seeds:=[]
	for f in w._flocks:
		for b in f.birds:seeds.append([b.seed,b.phase,b.pace])
	var castdata:=[]
	for z in range(-87,56,3):
		for x in range(-102,102,3):
			var p:=Vector3(x,0,z);castdata.append(w.cast_blocked(p))
	return {"rng":w.motion_rng.state,"rise_count":w.rise_spots.size(),"cast_samples":castdata.size(),"rises":str(w.rise_spots).sha256_text(),"cast":str(castdata).sha256_text(),"birds":str(seeds).sha256_text(),"every":w.rise_every,"jump":w.jump_share,"boto":w._next_boto}

func run()->void:
	var w=A.new();w.place_id="amazon_blackwater"
	var real_scan:=OS.get_cmdline_user_args().has("--scanned")
	w.scanned=real_scan
	root.add_child(w)
	if OS.get_cmdline_user_args().has("--baseline"):
		var sig:=signature(w)
		print("AMAZON_IMMUTABLE ",JSON.stringify(sig))
		w.set_audible(true);var audible_rng:int=w.motion_rng.state;w.set_audible(false)
		print("AMAZON_AFTER_M ",audible_rng," shots=",w.rise_spots.size()," start=",sig.rng)
		w.free();quit(0);return
	var life=w.get_node_or_null("AmazonLife")
	if life==null:printerr("Missing map hook");w.free();quit(1);return
	print("AMAZON_IMMUTABLE ",JSON.stringify(signature(w)))
	ck(w._flocks.size()==3 and w._flocks[0].birds.size()==4 and w._flocks[1].birds.size()==3 and w._flocks[2].birds.size()==6,"all original RNG flight guides and order")
	ck(not w._flocks[2].node.visible and life.tern.multimesh.visible_instance_count==2 and life.macaw.multimesh.visible_instance_count==2,"only true river terns and macaws visible")
	ck(not life.flash.visible and life.flash.multimesh.instance_count==24,"24 original firefly draws, zero unproven lights in afternoon")
	ck(w._emitters.size()==4,"keep all four original calls and locations for M RNG")
	for s in [H.SHORE,H.RAFT,H.FAR,H.WEST,H.EAST]:
		var a=load(s);ck(a is AudioStreamOggVorbis and a.get_length()>20.0 and a.loop,"field bed loops: "+s)
	ck(w._emitters[0].stream.resource_path=="res://maps/audio/engine.ogg" and w._emitters[1].stream.resource_path==H.RAFT and w._emitters[2].stream.resource_path==H.WEST and w._emitters[3].stream.resource_path==H.EAST,"recordings spatially assigned, moored engine unchanged")
	topology(life.tern.multimesh.mesh,"tern");topology(life.macaw.multimesh.mesh,"macaw")
	ck(life.tern.multimesh.mesh.get_aabb().size.x>.50 and life.tern.multimesh.mesh.get_aabb().size.x<.52,"half-metre tern span")
	ck(life.macaw.multimesh.mesh.get_aabb().size.z>.77 and life.macaw.multimesh.mesh.get_aabb().size.z<.82,"macaw has genuinely long tail")
	ck(w.rise_every==9. and w.jump_share==.3 and w.rise_spots.size()>150 and w.last_rise.is_empty(),"no new fishing event")
	var state:int=w.motion_rng.state;life.install_fish()
	ck(w.motion_rng.state==state and is_instance_valid(life.bass),"existing optional visual fish uses no game random draws")
	if is_instance_valid(life.bass):
		var fish=life.bass
		ck(fish._model.scene_file_path.ends_with("catch/models/peacock_bass.glb") and fish._player.has_animation(&"Swim"),"actual existing textured and jointed speckled bass")
		var ok:=true;var minbed:=INF
		for i in 192:
			var p:=H.bass_point(TAU*i/192.0)
			var bed:float=w.drawn_height(p.x,p.z);minbed=minf(minbed,p.y-bed)
			ok=ok and bed<p.y-.26 and not w.cast_blocked(p) and p.y<-.95
		ck(ok,"submerged route/cast sites clear, minimum bed margin "+str(minbed))
		life.startle(fish.position+Vector3.UP,1.);ck(life.alarm==1 and w.last_rise.is_empty(),"a real splash only startles decorative fish")
	ck(H.forest_dbs("day","clear").x>H.forest_dbs("day","rain").x+10 and H.forest_dbs("night","clear").x< -75,"local daytime wildlife hushing")
	var a:=signature(w)
	w.set_audible(true);var audible_rng:int=w.motion_rng.state;w.set_audible(false)
	print("AMAZON_AFTER_M ",audible_rng," shots=",w.rise_spots.size()," start=",a.rng)
	print("AMAZON_LIFE ",success," passed ",failed," failed")
	w.free();quit(0 if failed==0 else 1)
