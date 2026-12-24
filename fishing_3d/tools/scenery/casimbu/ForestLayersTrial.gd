extends 'res://tools/scenery/casimbu/RapidsBedTrial.gd'
const Layers=preload('res://maps/photoreal/CasimbuForestLayers.gd')
func tris_of(m:Mesh)->int:
	var n:=0
	for k in m.get_surface_count():
		var a:Array=m.surface_get_arrays(k)
		n+=(a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX]!=null else a[Mesh.ARRAY_VERTEX].size())/3
	return n
func run():
	var args:=OS.get_cmdline_user_args()
	var w=load('res://maps/MapCatalog.gd').create('casimbu_riffle')
	w.scanned=true
	var start:=Time.get_ticks_msec()
	w.make()
	var snap:=snapshot(w)
	print('FOREST_SNAPSHOT ',snap)
	if args.size()>1:
		var f:=FileAccess.open(args[1],FileAccess.WRITE);f.store_string(JSON.stringify(snap))
	if args.size()>0 and args[0]=='candidate':
		var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[2]))
		for k in old:check(old[k]==snap[k],'baseline identical '+k)
		var counts:Dictionary=w.get_meta('casimbu_far_layers',{})
		print('FOREST_COUNTS ',counts)
		check(counts.get('emergents',0)>=6,'6–10 emergent trees')
		check(counts.get('ridge_counts',[0,0])[0]>=8 and counts.get('ridge_counts',[0,0])[1]>=8,'two layered ridge rows')
		check(counts.get('vine_count',0)>=6,'vine curtain')
		var islands:Array=w.get_meta('casimbu_crevice_roots',[])
		check(islands.size()>=12,'island rooted clusters')
		var tris:=0;var fixed:=0;var low:=0;var shadow:=0
		var sides:Dictionary={}
		for n in w.get_children():
			if not n.has_meta('casimbu_forest_layer') or str(n.name).begins_with("CasimbuCreviceShrub"):continue
			if n.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:shadow+=1
			if n is MultiMeshInstance3D:
				tris+=tris_of(n.multimesh.mesh)*n.multimesh.instance_count
				var poses:Array=n.get_meta('new_poses')
				if str(n.name).begins_with('CasimbuFarRidge') and str(n.name).ends_with('leaf'):
					for t:Transform3D in poses:
						fixed+=1
						var side:float=signf(t.origin.x-w.cx(t.origin.z))
						sides[side]=int(sides.get(side,0))+1
						check(float(w.shore(t.origin.x,t.origin.z))>=3. and w._outer_ridges.has_surface(t.origin.x,t.origin.z),"dry real outer support")
						check(absf(t.origin.y-w._outer_ridges.support_y(w,t.origin.x,t.origin.z)+.18)<.01,'actual ridge ground support')
				if str(n.name).begins_with('CasimbuCreviceShrub') and str(n.name).ends_with('leaf'):
					for t:Transform3D in poses:
						check(t.basis.y.length()>=.55 and t.basis.y.length()<=1.19,'low shrub height')
						low+=1
			elif n is MeshInstance3D:tris+=tris_of(n.mesh)
		check(fixed>=16 and sides.size()==2,"both banks rooted in world space")
		check(shadow==0,'new shadow caster absent')
		check(tris*2<=250000,"supplemental outer forest main and mirror; r19 island budget separate")
		print('FOREST_MESH tris=',tris,' main_mirror=',tris*2,' world_trees=',fixed,' low_shrubs=',low,' roots=',islands.size(),' shadow=',shadow)
	w.free()
	print('FOREST CHECKS ',checks,' FAIL ',failures,' ms ',Time.get_ticks_msec()-start)
	quit(1 if failures else 0)
