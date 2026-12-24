extends SceneTree
## Actual scanned full-map grass geometry, placement and budget check; does
## not pretend the dummy renderer's MultiMesh transform reads or p95 are real.
const Grass=preload("res://maps/photoreal/CasimbuGrass.gd")
const VIEWS="res://tools/scenery/look/views/casimbu_riffle.json"
var checks:=0
var failures:=0
func _initialize(): run.call_deferred()
func check(ok:bool,msg:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<=20: printerr("GRASS_FAIL ",msg)
func run():
	var began:=Time.get_ticks_msec()
	var world=load("res://maps/MapCatalog.gd").create("casimbu_riffle")
	world.scanned=true
	root.add_child(world)
	await process_frame
	var report:Dictionary=world.get_meta("casimbu_grass_report",{})
	check(not report.is_empty(),"no actual grass install result")
	if report.is_empty():
		quit(1)
		return
	print("grass report ",report)
	check(report.rng_unchanged,"construction/motion RNG consumed")
	var source:int=0
	var placed:int=0
	for i in 3:
		source+=int(report.source_counts[i])
		placed+=int(report.placed_counts[i])
		check(report.placed_counts[i]>.9*report.source_counts[i],"retains >90% original band poses "+str(i))
	check(source>=500,"actual source bank scatter nontrivial")
	var total_skip:=0
	for num in report.skipped.values(): total_skip+=int(num)
	check(source==placed+total_skip,"every legacy pose accounted")
	var view:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(VIEWS))
	var budget={}
	for id:String in view: budget[id]=[0,0]
	var near_count:=0
	var mid_count:=0
	var mirror_count:=0
	var min_gap:=INF
	var max_gap:=-INF
	var mesh_forms:Array=Grass.forms()
	for n:Node in world.get_children():
		if not n.has_meta("casimbu_grass"): continue
		var m:Dictionary=n.get_meta("casimbu_grass")
		var mm:MultiMesh=n.multimesh
		check(mm.instance_count==m.rows.size(),"actual batch instance count")
		check(mm.mesh!=null and m.triangles>0,"actual scanned mesh")
		var total:int=mm.instance_count*int(m.triangles)
		if m.level==0: near_count+=mm.instance_count
		else: mid_count+=mm.instance_count
		check(n.layers==(1 if m.reflecting else 4),"exact eye/mirror mask")
		check(not m.reflecting or m.level==1,"mirror uses original mid only")
		if m.reflecting: mirror_count+=mm.instance_count
		for row:Dictionary in m.rows:
			var tf:Transform3D=row.pose
			var expected_mirror:bool=m.level==1 and (m.band==0 or (m.band==1 and float(world.shore(tf.origin.x,tf.origin.z))-2.5*float(row.radius)<=3.0))
			check(m.reflecting==expected_mirror,"actual shore footprint mirror eligibility")
			var form:Dictionary=mesh_forms[row.variant][m.level]
			check(tf.basis.determinant()>0.0,"non-degenerate basis, correct winding")
			check(Vector2(tf.origin.x-row.root.x,tf.origin.z-row.root.z).length()<.00001,"old root XZ unchanged")
			check(row.radius<=Grass.MAX_FOOTPRINT+.00001,"bounded footprint")
			# Exact full root range calculated by the actual install against
			# the real drawn ground; independently resample the input geometry
			# as well without doubling every vertex call at CI runtime.
			check(row.root_high<.002 and row.root_low>=-(Grass.MAX_ROOT_SPREAD+Grass.GROUND_GAP+.003),"install full root range")
			check(Vector2(tf.origin.x-world.SHELF.x,tf.origin.z-world.SHELF.z).length()-row.radius>=5.8-.001,"footprint entirely outside shelf")
			for j in range(0,form.vertices.size(),43):
				var p:Vector3=tf*form.vertices[j]
				check(p.is_finite() and Vector2(p.x-world.SHELF.x,p.z-world.SHELF.z).length()>=5.8-.001,"shelf clearance")
				if m.band!=2: check(not world._in_clump(p.x,p.z),"no kit overlap actual vertex")
			for j in range(0,form.root_samples.size(),11):
				var p:Vector3=tf*form.root_samples[j]
				var gap:float=p.y-world.drawn_height(p.x,p.z)
				min_gap=minf(min_gap,gap)
				max_gap=maxf(max_gap,gap)
				check(gap<=.002 and gap>=-(Grass.MAX_ROOT_SPREAD+Grass.GROUND_GAP+.003),"actual root contact")
		for id:String in view:
			var v:Array=view[id]
			var eye:=Vector3(v[0][0],v[0][1],v[0][2])
			if v.size()>2: eye.y=world.drawn_height(eye.x,eye.z)+1.62
			for k in 2:
				var camera:=eye
				if k==1:
					if (n.layers&1)==0: continue
					camera.y=-camera.y
				var d:float=camera.distance_to(m.centre)
				if d>=n.visibility_range_begin and d<=n.visibility_range_end:
					budget[id][k]+=total
	check(near_count==placed and mid_count==placed,"two levels, one matching pose each")
	check(mirror_count>0 and mirror_count<placed,"shoreline reflection retained, inland excluded")
	print("grass mirror pose count ",mirror_count," / ",placed)
	for id:String in budget:
		var a:Array=budget[id]
		print("grass geometry ",id," main+mirror conservative no frustum ",a[0],"+",a[1],"=",a[0]+a[1])
		check(a[0]+a[1]<=2000000,"grass budget main+mirror under 2M "+id)
	print("GRASS sampled actual roots ",min_gap,"..",max_gap,"; checks ",checks," failures ",failures," build+test ms ",Time.get_ticks_msec()-began)
	quit(1 if failures else 0)
