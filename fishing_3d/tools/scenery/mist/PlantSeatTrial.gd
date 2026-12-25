extends 'res://tools/scenery/mist/GraniteLandformTrial.gd'
const Seat=preload('res://maps/photoreal/mist/MistPlantSeat.gd')
const Cover=preload('res://maps/photoreal/ScanCover.gd')
func run()->void:
	var world=load('res://maps/MapCatalog.gd').create('mist_valley')
	world.add_child(world.sun);world.add_child(world.reflection);world.reflection.add_child(world.mirror)
	world.scanned=false;world.terrain();world._made=true;root.add_child(world)
	await physics_frame;await physics_frame
	world.scanned=true;world._learn_look()
	var soil=preload('res://maps/photoreal/GroundPatch.gd').new()
	soil._half=100.;soil._step=1.;soil._row=201
	var actual:PackedVector3Array=world._land.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	soil._heights.resize(actual.size())
	for i in actual.size():soil._heights[i]=actual[i].y
	world._soil=soil
	world.dress=preload('res://maps/photoreal/MistWaterPlates.gd').Dress.new(world)
	world.dress.soil=soil
	print('SEAT_TRIAL actual terrain source, look=',world.look.get('dress',{}).size())
	var parts:=Granite.plan(world)
	world.set_meta('mist_granite_prepared',{'parts':parts,'material':StandardMaterial3D.new()})
	# Exact projected target box, without pretending tree/water occlusion
	# or a GPU image. The common pool/flank joint spans a shared bank-depth
	# interval; measure both actual shell roofs at the two edges.
	var roi:={}
	var roof_parts:=0
	for part:Dictionary in parts:
		var seen:=0
		for p:Vector3 in part.top_vertices:
			if p.y<world.drawn_height(p.x,p.z)+.004:continue
			var pixel:=Seat._pixel(world,p,-7.,47.)
			if Rect2(0,385,860,150).has_point(pixel):
				roi[Vector2i(floori(pixel.x/40.),floori(pixel.y/40.))]=true
				seen+=1
		if seen>0:roof_parts+=1
	var bins:=Seat._bins(world)
	var both:=0
	var seam_samples:=0
	for j in range(4,21):
		var roofs:=0
		for z in [-26.25,-25.95]:
			var x:=Granite._shore_x(world,Vector2(j*.5,z),-1.)
			var top:float=-INF
			for f:Array in bins.get(Vector2i(floori(x/Seat.CELL),floori(z/Seat.CELL)),[]):
				var hit=Geometry3D.ray_intersects_triangle(Vector3(x,48,z),Vector3.DOWN,f[0],f[1],f[2])
				if hit!=null:top=maxf(top,hit.y)
			if is_finite(top):roofs+=1
		seam_samples+=1
		if roofs==2:both+=1
	print('SEAT_GRANITE_TARGET projected_parts=',roof_parts,' occupied_40px_cells=',roi.size(),' shared_seam_pair_samples=',both,'/',seam_samples,' (projection only, no full-scene occlusion)')
	check(roof_parts>0 and both>0,'opposite bank target or common joint absent')
	# Actual source sow recipe, not an invented population. Ground heap
	# texture starts empty here; full live woods/props and GPU not simulated.
	var dress=world.dress
	dress._rng.seed=int(dress.rows.get('seed',20261222))
	var stand:=FastNoiseLite.new();stand.seed=int(dress.rows.get('stand',77));stand.frequency=.085
	for id in ['weed_plantain','weed_clover','weed_dandelion','weed_sorrel','weed_nettle','weed_sedge','weed_stems','weed_moss','bank','grass','meadow','fern','shrub','herb','dock','branch','litter']:
		dress._sets[id]=[]
	dress._sow(stand)
	var rng:int=world._construction_rng.state
	var sow_rng:int=dress._rng.state
	var bodies:int=world.find_children('*','CollisionObject3D',true,false).size()
	var before_land:=var_to_bytes(world._land.mesh.surface_get_arrays(0))
	var wind:int=world._windy.size()
	var moved:=0;var total:=0
	for row in [['grass','bank'],['grass','grass'],['meadow','meadow'],['fern','fern'],['herb','herb'],['dock','dock'],['shrub','shrub']]:
		var forms:=Cover.forms(world,row[0])
		world._windy.resize(wind)
		print('SEAT_TRIAL models ',row[0],' forms=',forms.size(),' source=',dress._sets[row[1]].size())
		check(not forms.is_empty(),'actual imported scan forms missing '+row[0])
		var src:Array=dress._sets[row[1]]
		var dst:=Seat.seat(world,row[0],src)
		check(src.size()==dst.size(),'placement count changed')
		for i in src.size():
			total+=1
			var a:Transform3D=src[i];var b:Transform3D=dst[i]
			check(a.basis==b.basis and a.origin.x==b.origin.x and a.origin.z==b.origin.z,'changed original XZ/basis')
			if a!=b:
				moved+=1
				check(Seat._target(world,a.origin) and a.origin.y>=b.origin.y and a.origin.y-b.origin.y<=.42001,'outside bounded correction')
		check(world._windy.size()==wind,'wind registry modified')
	print('SEAT_SOW source_total=',total,' moved=',moved,' report=',world.get_meta('mist_plant_seat_report',{}))
	check(sow_rng==dress._rng.state and rng==world._construction_rng.state,'RNG changed')
	check(bodies==world.find_children('*','CollisionObject3D',true,false).size() and before_land==var_to_bytes(world._land.mesh.surface_get_arrays(0)),'terrain/collider changed')
	# Exercise the actual _slopes entry using original world transforms and
	# original spread. Dummy engine cannot read back MultiMesh GPU transforms.
	var pre_nodes:int=world.get_child_count()
	world._slopes()
	print('SEAT_SLOPES nodes=',world.get_child_count()-pre_nodes,' report=',world.get_meta('mist_plant_seat_report',{}))
	check(world.get_child_count()>pre_nodes,'actual slope planting missing')
	check(sow_rng==dress._rng.state and rng==world._construction_rng.state and bodies==world.find_children('*','CollisionObject3D',true,false).size(),'slope RNG/colliders changed')
	Seat.finish(world)
	check(not world.has_meta('mist_seat_bins'),'temporary geometry bins leaked')
	world.remove_meta('mist_granite_prepared')
	print('MistPlantSeatTrial checks=',checks,' errors=',failures)
	world.dress=null;world._soil=null;soil.free();world.queue_free();await process_frame;quit(1 if failures else 0)
