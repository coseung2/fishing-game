extends SceneTree
const B=preload('res://maps/photoreal/CasimbuLeafBlades.gd')
const L=preload('res://maps/photoreal/CasimbuLeaves.gd')
const T=preload('res://maps/photoreal/CasimbuTrees.gd')
var checks:=0
var errors:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:
		errors+=1
		if errors<30:printerr(msg)
func tris(m:Mesh)->int:
	var ar:Array=m.surface_get_arrays(0)
	return ar[Mesh.ARRAY_INDEX].size()/3
func area_report(m:Mesh)->Dictionary:
	var a:Array=m.surface_get_arrays(0);var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX];var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var col:PackedColorArray=a[Mesh.ARRAY_COLOR];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var surface:=0.;var leaves:=0.;var stems:Array=[];var group:Array=[];var bases:=PackedVector3Array();var seeds:={}
	for i in range(0,ix.size(),3):
		var ia:int=ix[i];var ib:int=ix[i+1];var ic:int=ix[i+2]
		var q:Vector3=(p[ic]-p[ia]).cross(p[ib]-p[ia]);var tri_area:float=q.length()*.5;surface+=tri_area
		ck(tri_area>1.e-12 and p[ia].is_finite() and p[ib].is_finite() and p[ic].is_finite(),'degenerate/nonfinite')
		for k in [ia,ib,ic]:
			ck(n[k].is_finite() and absf(n[k].length()-1.)<.003 and uv[k].is_finite(),'invalid normal/uv')
			seeds[roundi(col[k].b*1000000.)]=true
		if col[ia].a>.5:
			leaves+=tri_area
			for k in [ia,ib,ic]:
				if absf(uv[k].x-.5)<.00001 and uv[k].y<.00001:bases.append(p[k])
		else:
			group.append([ia,ib,ic])
			if group.size()==4:
				var base:Vector3=(p[group[0][0]]+p[group[0][1]]+p[group[0][2]])/3.
				var tip:=Vector3.INF;var vol:=0.;var edges:={}
				for f:Array in group:
					var pa:Vector3=p[f[0]];var pb:Vector3=p[f[1]];var pc:Vector3=p[f[2]];vol-=(pa-base).dot((pb-base).cross(pc-base))/6.
					for k:int in f:
						if uv[k].y>.9:tip=p[k]
					for e:Array in [[pa,pb],[pb,pc],[pc,pa]]:
						var x:=str(Vector3i((e[0]*1.e7).round()));var y:=str(Vector3i((e[1]*1.e7).round()));var key:=x+'|'+y if x<y else y+'|'+x
						edges[key]=edges.get(key,Vector2i.ZERO)+Vector2i(1,1 if x<y else -1)
				ck(vol>0. and tip.is_finite() and edges.size()==6,'twig volume/topology')
				for edge in edges.values():ck(edge==Vector2i(2,0),'twig open/reversed edge')
				stems.append([base,tip]);group.clear()
	ck(group.is_empty(),'incomplete twig')
	return {'surface':surface,'leaves':leaves,'stems':stems,'bases':bases,'seeds':seeds}
func run():
	var reports:=[]
	# Optional original-source comparison only in the isolated audit tree.
	var original=null
	if ResourceLoader.exists("res://maps/photoreal/CasimbuLeavesOriginal.gd"):original=load("res://maps/photoreal/CasimbuLeavesOriginal.gd")
	for tall:bool in [false,true]:
		for v in 4:
			var kind:Array=L.KINDS[(v+2)%4] if tall else L.KINDS[v]
			var metre:float=kind[2]/(27. if tall else 15.2);var seed_value:int=v+(10 if tall else 0);var sockets:Array=T.attachments(v,tall)
			var blade:=B.mesh(sockets,kind[0],metre,seed_value);var again:=B.mesh(sockets,kind[0],metre,seed_value)
			var mid:=L._crown(sockets,kind[0],0,metre,seed_value,true);var old:=L._crown(sockets,kind[0],0,metre,seed_value)
			var expected:int={'broad':448,'palmate':512,'pinnate':656}[kind[0]]
			ck(tris(blade)==sockets.size()*expected and tris(mid)==sockets.size()*64 and tris(old)==sockets.size()*64,'triangle budget')
			ck(var_to_bytes(blade.surface_get_arrays(0))==var_to_bytes(again.surface_get_arrays(0)),'determinism')
			if original!=null:
				for level in 4:
					var orig:Mesh=original._crown(sockets,kind[0],level,metre,seed_value)
					var unchanged:Mesh=L._crown(sockets,kind[0],level,metre,seed_value)
					ck(var_to_bytes(orig.surface_get_arrays(0))==var_to_bytes(unchanged.surface_get_arrays(0)),'byte exact unmodified legacy tier')
			var report:=area_report(blade);var oldr:=area_report(old);var midr:=area_report(mid)
			ck(report.seeds.keys().size()==midr.seeds.keys().size(),'ownership cardinality')
			for seed in report.seeds:ck(midr.seeds.has(seed),'missing mid dither bucket')
			var stems:Array=report.stems;var sampled:=0;var worst:=0.
			# Sample actual blade roots against actual twig centreline, with
			# conservative spatial hash to avoid scanning other crown groups.
			var grid:={}
			const C:=.035
			for e:Array in stems:
				var p0:Vector3=e[0];var p1:Vector3=e[1]
				var lo:=p0.min(p1)-Vector3.ONE*.00001;var hi:=p0.max(p1)+Vector3.ONE*.00001
				for x in range(floori(lo.x/C),floori(hi.x/C)+1):
					for y in range(floori(lo.y/C),floori(hi.y/C)+1):
						for z in range(floori(lo.z/C),floori(hi.z/C)+1):
							var key:=Vector3i(x,y,z)
							if not grid.has(key):grid[key]=[]
							grid[key].append(e)
			for i in range(0,report.bases.size(),17):
				var p:Vector3=report.bases[i];var gap:=INF
				var key:=Vector3i(floori(p.x/C),floori(p.y/C),floori(p.z/C))
				for e:Array in grid.get(key,[]):gap=minf(gap,p.distance_to(Geometry3D.get_closest_point_to_segment(p,e[0],e[1])))
				worst=maxf(worst,gap);sampled+=1
				ck(gap<.000005,'leaf not attached to physical twig')
			var scale_factor:float=pow(27. if tall else 15.2,2.)
			var fill:Dictionary=L._page(kind[0],false).fill;var mean_fill:=0.
			for n in fill.values():mean_fill+=float(n)/fill.size()
			reports.append({"variant":v,"tall":tall,"kind":kind[0],"tris":[tris(old),tris(mid),tris(blade)],"nominal_leaf_area_per_socket":report.leaves*scale_factor/sockets.size(),"old_alpha_area_estimate":oldr.surface*mean_fill*scale_factor/sockets.size(),"support_samples":sampled,"max_gap":worst,"ownership":report.seeds.size()})
			print("CANOPY_SHAPE ",JSON.stringify(reports.back()))
	print("CANOPY_TRIAL ",JSON.stringify({"checks":checks,"errors":errors,"reports":reports}))
	quit(1 if errors else 0)
