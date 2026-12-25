extends 'res://tools/scenery/mist/GraniteLandformTrial.gd'
const Dress=preload('res://maps/photoreal/ScanDress.gd')
const MistDress=preload('res://maps/photoreal/MistWaterPlates.gd')
const Trees=preload('res://maps/photoreal/ScanTrees.gd')
func run()->void:
	var w=load('res://maps/MapCatalog.gd').create('mist_valley')
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=false;w.terrain();w._made=true;root.add_child(w)
	await physics_frame;await physics_frame
	w.scanned=true;w._learn_look()
	var before= Dress.new(w)
	var after= MistDress.Dress.new(w)
	var stand:=FastNoiseLite.new();stand.seed=int(before.rows.get('wood',{}).get('seed',404));stand.frequency=.05
	var old:={'pine_a':[],'pine_b':[],'fir_a':[],'fir_b':[],'broad_a':[],'broad_b':[]}
	var current:=old.duplicate(true)
	w.dress=before
	before._grow(old,stand,before.rows.get('wood',{}))
	w.dress=after
	var rng:int=w._construction_rng.state
	var bodies:int=w.find_children('*','CollisionObject3D',true,false).size()
	after._grow(current,stand,after.rows.get('wood',{}))
	var n:=0;var changed:=0
	var eye:=Vector3(8.5,w.drawn_height(8.5,-22.5)+1.62,-22.5)
	var meshes:Array=Trees.meshes(w,'broad_a')
	var old_top:float=-INF;var new_top:float=-INF
	for id:String in old:
		check(old[id].size()==current[id].size(),'young tree population changed')
		for i in old[id].size():
			var a:Transform3D=old[id][i];var b:Transform3D=current[id][i]
			n+=1
			check(a.origin==b.origin,'tree anchor moved')
			if a!=b:
				changed+=1
				check(id=='broad_a' and Vector2(a.origin.x-8.820938,a.origin.z+23.09527).length()<.08,'unrelated tree changed')
				check(is_equal_approx(b.basis.y.length(),.92),'sapling final height different')
				for m:Mesh in meshes.slice(0,3):
					var size:float=Trees.height(id)
					var scaled_a:=Transform3D(a.basis/size,a.origin)
					var scaled_b:=Transform3D(b.basis/size,b.origin)
					old_top=maxf(old_top,(scaled_a*m.get_aabb()).end.y)
					new_top=maxf(new_top,(scaled_b*m.get_aabb()).end.y)
	check(changed==1,'target exact source not corrected')
	check(old_top>eye.y and new_top<eye.y-.35,'foliage still reaches normal eye level')
	check(rng==w._construction_rng.state and bodies==w.find_children('*','CollisionObject3D',true,false).size(),'RNG/collider altered')
	print('STANCE_PROBE total_young=',n,' changed=',changed,' original_canopy_top=',old_top,' new_top=',new_top,' eye=',eye,' report=',w.get_meta('mist_stance_prune_report',{}))
	print('StanceSaplingTrial checks=',checks,' errors=',failures)
	w.dress=null;w.queue_free();await process_frame;quit(1 if failures else 0)
