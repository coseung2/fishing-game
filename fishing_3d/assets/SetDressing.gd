extends RefCounted
const Props=preload('res://assets/Props.gd')
const HeroApproach=preload('res://assets/HeroApproach.gd')
var world
var makers={}
func prop(id,x,y,z,angle=0.0):
	var o=makers[id].call()
	world.add_child(o)
	o.position=Vector3(x,y,z)
	o.rotation.y=angle
	return o
func model(id,x,y,z,span,angle=0.0):
	var model_root=load('res://assets/models/'+id+'.glb').instantiate()
	var pivot=Node3D.new()
	world.add_child(pivot)
	pivot.add_child(model_root)
	var bounds=AABB()
	var first=true
	for mesh in model_root.find_children('*','MeshInstance3D',true,false):
		var box=preload('res://maps/MapBase.gd').within(mesh,world)*mesh.get_aabb()
		bounds=box if first else bounds.merge(box)
		first=false
		mesh.visibility_range_end=55 if span<1.1 else 95
		mesh.visibility_range_end_margin=4
	if first:
		push_error('Empty scenery: '+id)
		return
	model_root.position-=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	pivot.scale=Vector3.ONE*span/maxf(.01,bounds.size[bounds.size.max_axis_index()])
	pivot.rotation.y=angle
	pivot.position=Vector3(x,y,z)
func place(scene):
	world=scene
	# Photoreal tier: the props' painted metal, wood and fabrics take the
	# place's scanned paint/surface materials (see Maps/photoreal spec), with
	# the shared prop scans for any flat wood/metal key the look leaves out.
	Props.bind_place(scene)
	for item in Props.catalog(scene): makers[item.id]=item.make
	# Keep the centre of the deck free for casting and walking.
	# Scanned library furniture: blocky primitive props read as toy bricks.
	model('plastic_monobloc_chair_01',.9,.58,31.6,.86,-.28)
	model('wooden_crate_01',1.02,.58,26.18,.72,.06)
	prop('rod_pod',.77,.58,23.58)
	model('metal_toolbox',-.98,.58,25.45,.44,.29)
	model('wooden_bucket_01',-1.04,.58,26.1,.55)
	model('wicker_basket_01',.92,.58,36.1,.48)
	var net=prop('keep_net',2.35,-.79,25.7)
	if world.scanned:
		# Most of it hangs under water, where the lake's mirror camera would
		# pick it up as poles standing in the reflection.
		for part in net.find_children('*','VisualInstance3D',true,false): part.layers=4
	model('lifebuoy',-1.06,.59,29.6,.65)
	model('fishermans_hat',1.04,1.02,26.16,.31,.9)
	model('wooden_crate_01',-.95,.58,35,.55)
	# The keeper's things by the shut door.
	var yard=world.height(4.0,43.6)
	model('wooden_crate_01',4.05,yard-.02,43.5,.62,.12)
	model('wooden_lantern_01',4.03,yard+.42,43.5,.36,.4)
	model('rubber_boots',4.2,yard-.01,40.62,.40,1.9)
	model('wooden_stool_01',3.95,yard-.02,44.35,.52,.3)
	model('wooden_picnic_table',-4,world.height(-4,41),41,2.15,.25)
	world.solid(Vector3(-4,world.height(-4,41)+.42,41),Vector3(1.8,.85,1.3))
	var board=prop('sign_info',-1.85,.56 if not world.scanned else .42,39.8,PI+.24)
	var rail=prop('guardrail',7,world.height(7,47)-(.0 if not world.scanned else .06),47)
	# Counterweight gate and its inlet on the opposite shore.
	var gate_z=-37.0
	var gate=prop('dam_gate',0,-.36,gate_z)
	if world.scanned:
		# Decades of weather: streaked concrete, dark and green where the lake
		# stands on it, and a sluice of old painted steel.
		var fid=preload('res://maps/Fidelity.gd')
		var wall=fid.wet_scan_material('concrete_wall_006',.42,Color('8f8c80'),-.36,.7,.75,.6)
		var leaf=fid.scan_material('green_metal_rust',.5,Color('6f7468'))
		var parts=gate.find_children('*','MeshInstance3D',true,false)
		for i in parts.size():
			if i<3 and wall!=null: parts[i].material_override=wall
			elif i<8 and leaf!=null: parts[i].material_override=leaf
	world.solid(Vector3(0,1.6,gate_z),Vector3(3.4,4,1.4))
	prop('drain_pipe',3,-.08,gate_z)
	prop('concrete_steps',0,0,gate_z+.15)
	prop('sign_warning',-2.25,world.height(-2.25,-39),-39,PI)
	for i in 4:
		var x=-6.0+i*2
		prop('railing',x,world.height(x,-40),-40)
		prop('buoy',x+2,0,-31.5)
	for i in 7: prop('lily_pads',-4-i*1.3,.012,30+sin(i*2.4)*1.52)
	var local=RandomNumberGenerator.new()
	local.seed=3251
	var species=['shrub_03','fern_02','grass_medium_02','rock_07','rock_09','tree_stump_01','weed_plant_02','dandelion_01','grass_medium_01','nettle_plant','shrub_02']
	for i in 108:
		var a=local.randf_range(-PI,PI)
		var pos=Vector2(sin(a),cos(a))*local.randf_range(37,52)
		var bank=world.shore(pos.x,pos.y)
		if bank<.25 or absf(bank-5)<1.7 or (absf(pos.x)<13 and pos.y>0) or (absf(pos.x)<8 and pos.y<0): continue
		var id=species[i%species.size()]
		if world.scanned:
			# Photoreal tier: settle the bank plants and stones onto the ground
			# and cull the small ones with distance.
			var small=i%species.size() in [2,6,7,8]
			world.scenery(id,Vector3(pos.x,world.height(pos.x,pos.y)-.06,pos.y),local.randf_range(.55,1.3),a,60 if small else 90)
		else:
			model(id,pos.x,world.height(pos.x,pos.y)-.11,pos.y,local.randf_range(.55,1.3),a)
	HeroApproach.place(world)
	if world.scanned and world.get('_soil')!=null:
		# What stands in the soil wears it.
		var steel=preload('res://maps/Fidelity.gd').scan_material('rusty_metal_02',.8,Color('9a9c98'))
		for part in rail.find_children('*','MeshInstance3D',true,false):
			if steel!=null: part.material_override=steel
		for thing in [rail,board,gate]: world._soil.stain(thing)
		for wall in world.footed: world._soil.stain(wall)
	Props.release()
