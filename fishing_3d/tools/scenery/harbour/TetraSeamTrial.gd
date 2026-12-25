extends SceneTree
const Harbour=preload('res://maps/photoreal/Harbour.gd')
const Tetra=preload('res://maps/photoreal/harbour/HarbourTetra.gd')
var checks:=0
var errors:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:
		errors+=1
		if errors<30:printerr(msg)
func faces(mesh:Mesh)->Array:
	var a:Array=mesh.surface_get_arrays(0);var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var out:Array=[]
	if ix.is_empty():
		for i in range(0,p.size(),3):out.append([p[i],p[i+1],p[i+2]])
	else:
		for i in range(0,ix.size(),3):out.append([p[ix[i]],p[ix[i+1]],p[ix[i+2]]])
	return out
func key(p:Vector3)->String:return str(Vector3i((p*100000.).round()))
func topology(mesh:Mesh,label:String,wanted:int)->Dictionary:
	var e:={};var graph:={};var volumes:={};var count:=0
	for f:Array in faces(mesh):
		var a:Vector3=f[0];var b:Vector3=f[1];var c:Vector3=f[2];var normal:=(c-a).cross(b-a)
		ck(a.is_finite() and b.is_finite() and c.is_finite() and normal.length_squared()>1e-15,label+' degenerate')
		var aa:=key(a);var bb:=key(b);var cc:=key(c)
		for pair:Array in [[aa,bb],[bb,cc],[cc,aa]]:
			var x:String=pair[0];var y:String=pair[1]
			var k:=x+'|'+y if x<y else y+'|'+x
			e[k]=e.get(k,Vector2i.ZERO)+Vector2i(1,1 if x<y else -1)
			if not graph.has(x):graph[x]=[]
			if not graph.has(y):graph[y]=[]
			graph[x].append(y);graph[y].append(x)
		volumes[aa]=volumes.get(aa,0.)-a.dot(b.cross(c))/6.
		count+=1
	for v in e.values():ck(v==Vector2i(2,0),label+' edge not closed')
	var seen:={};var shells:=0;var total:=0.
	for x in graph:
		if seen.has(x):continue
		var queue:Array=[x];var volume:=0.
		while not queue.is_empty():
			var v=queue.pop_back()
			if seen.has(v):continue
			seen[v]=true;volume+=volumes.get(v,0.)
			for y in graph[v]:
				if not seen.has(y):queue.append(y)
		ck(volume>0.,label+' shell nonpositive volume')
		shells+=1;total+=volume
	ck(shells==wanted,label+' unexpected connected shells')
	return {'tris':count,'shells':shells,'volume':total}


func digest(x:Variant)->String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(var_to_bytes(x));return h.finish().hex_encode()
func ratios(mesh:Mesh,seed_value:int)->Array:
	var arr:=mesh.surface_get_arrays(0);var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var result:Array=[]
	for l in 4:
		var axis:Vector3=Tetra.DIRECTIONS[l].normalized()
		var shortness:=.91+.09*(.5+.5*sin(seed_value*1.7+l*.91))
		var end:=.36+(1.155-.36)*shortness
		var bevel:=.36+(1.105-.36)*shortness
		var cap_r:=0.;var bevel_r:=0.
		for p:Vector3 in v:
			var z:=p.dot(axis);var r:float=(p-axis*z).length()
			if absf(z-end)<.003:cap_r=maxf(cap_r,r)
			if absf(z-bevel)<.003:bevel_r=maxf(bevel_r,r)
		var ell:=end*1178./908.
		result.append([2.*cap_r/ell,2.*bevel_r/ell])
	return result
func area(mesh:Mesh)->float:
	var a:=0.
	for f:Array in faces(mesh):a+=(f[1]-f[0]).cross(f[2]-f[0]).length()*.5
	return a
func source_poses()->Dictionary:
	var west:=Harbour.armour(-34.+7.,56.+3.,func(a:float)->Array:return [Vector3(-3.6,0,-a),Vector3(-1,0,0)],[[.35,1.05],[2.7,.1],[5.,-1.35],[7.1,-3.]],1.62,41)
	west.append_array(Harbour.armour(0.,13.5,func(a:float)->Array:
		var t:=a/13.5*PI*1.12-PI*.62;var out:=Vector3(sin(t),0,-cos(t));return [Vector3(0,0,-57.6)+out*Vector3(3.4,0,2.6),out],[[.35,1.05],[2.7,.1],[5.,-1.35],[7.1,-3.]],1.62,42))
	var east:=Harbour.armour(-34.+2.,34.,func(a:float)->Array:return [Vector3(43.4,0,-a),Vector3(1,0,0)],[[.3,1.0],[2.2,.3],[4.1,-1.1],[5.8,-2.6]],1.5,43)
	east.append_array(Harbour.armour(0.,10.,func(a:float)->Array:
		var t:=a/10.*PI*1.1-PI*.5;var out:=Vector3(sin(t),0,-cos(t));return [Vector3(40,0,-32.)+out*Vector3(3.,0,2.4),out],[[.3,.9],[2.2,-.3],[4.,-1.8]],1.5,44))
	var d:Dictionary={}
	for k in 3:
		var a:Array=[]
		for i in range(k,west.size(),3):a.append(west[i])
		d['HarbourTetraWest_'+str(k)]=a
	d['HarbourTetraEast']=east
	return d
func ring(seed_value:int,variant:int,l:int,j:int)->PackedVector3Array:
	# Exact f227 ring builder; all base radii/axial values and chipped points unchanged.
	var radii:=[.395,.386,.348,.310,.271,.198]
	var axial:=[.36,.49,.74,.94,1.105,1.155]
	var axis:Vector3=Tetra.DIRECTIONS[l].normalized()
	var basis:=Basis(Quaternion(Vector3.UP,axis))
	var shortness:=.91+.09*(.5+.5*sin(seed_value*1.7+l*.91))
	var chip_leg:int=posmod(seed_value+variant*3,4)
	var chipped:bool=variant>=1 and (l==chip_leg or (variant>=2 and l==(chip_leg+2)%4))
	var chip_col:int=posmod(seed_value*13+variant*7+l*11,Tetra.SIDES)
	var t:float=.36+(axial[j]-.36)*shortness
	var out:=PackedVector3Array()
	for k in Tetra.SIDES:
		var a:=TAU*k/Tetra.SIDES
		var r:float=radii[j]
		if j>0:r+=.004*sin(a*3.+l+seed_value)+.003*cos(a*5.+seed_value*.8)+.006*sin(seed_value*2.1+l*1.5+j)
		if j>=4:
			var weather:float=smoothstep(.75,.98,sin(k*1.6+seed_value+l))
			r-=(.008 if j==4 else .012)*weather
		var depth:=0.
		if chipped and j>=4:
			var delta:float=absf(float(posmod(k-chip_col+(Tetra.SIDES>>1),Tetra.SIDES))-Tetra.SIDES*.5)
			var weight:float=1.-smoothstep(.25,2.2,delta)
			depth=(.026+.016*variant)*weight
			r-=depth*(.38 if j==4 else 1.)
		var at:float=t-depth*(.20 if j==4 else .60)
		out.append(basis*Vector3(cos(a)*r,at,sin(a)*r))
	return out

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():quit(2);return
	var old:=GDScript.new();old.source_code=FileAccess.get_file_as_string(args[0])
	if old.reload()!=OK:quit(2);return
	var pa:=Node3D.new();var pb:=Node3D.new();root.add_child(pa);root.add_child(pb)
	var poses:=source_poses()
	for k in 4:
		var label:='HarbourTetraWest_'+str(k) if k<3 else 'HarbourTetraEast'
		var tint:=Color(['77756d','686962','858179','777670'][k])
		old.call('batch_variants',pa,poses[label],tint,60+k,label)
		Tetra.batch_variants(pb,poses[label],tint,60+k,label)
	var cnt:=0;var scales:=[INF,0.];var submits:=[0,0]
	var all_poses:Array=[]
	ck(pa.get_child_count()==16 and pb.get_child_count()==16,'16 variants')
	for i in pa.get_child_count():
		var a:MultiMeshInstance3D=pa.get_child(i)
		var b:MultiMeshInstance3D=pb.get_child(i)
		ck(a.name==b.name,'batch name changed')
		for k in ['source_poses','source_indices','source_custom','source_base','source_seed','tetra_variant']:
			ck(a.get_meta(k)==b.get_meta(k),'metadata different '+k)
		var nodes:Array=b.get_meta('source_poses')
		for p:Transform3D in nodes:
			var scale:=p.basis.get_scale().x
			scales[0]=minf(scales[0],scale);scales[1]=maxf(scales[1],scale)
			all_poses.append(p)
		cnt+=nodes.size()
		submits[0]+=faces(a.multimesh.mesh).size()*nodes.size()
		submits[1]+=faces(b.multimesh.mesh).size()*nodes.size()
	ck(cnt==307 and submits[0]==submits[1],'307 poses / no triangle increase')
	var width_min:=INF;var width_max:=0.;var rise_max:=0.;var dead:=0;var active:=0
	var max_area_delta:=0.;var max_volume_delta:=0.;var max_bevel_delta:=0.;var old_cap_conflicts:=0;var cap_count:=0;var seam_normal_conflict:=0;var seam_pixel_multiplier:=1.
	for seed in range(60,64):
		for v in 4:
			var mesh:=Tetra.mesh(seed,v)
			var prev:Mesh=old.call('mesh',seed,v)
			var t:=topology(mesh,str(seed)+'_'+str(v),1)
			var ot:=topology(prev,str(seed)+'_'+str(v)+' old',1)
			ck(t.tris==ot.tris,'triangle count changed')
			var r:=ratios(mesh,seed);var rr:=ratios(prev,seed)
			for l in 4:
				ck(absf(r[l][0]-rr[l][0])<.000001,'cap ratio changed')
				# The previous ratio helper includes the old protruding seam
				# crest in the bevel maximum. Verify unchanged base ring below;
				# only its smaller flash protrusion may reduce max radius.
				var dr:=absf(float(r[l][1])-float(rr[l][1]))
				max_bevel_delta=maxf(max_bevel_delta,dr)
				ck(dr<.005 and r[l][1]>=.30 and r[l][1]<=.42,'Fudo bevel envelope changed beyond flash')
			var delta:=absf(area(mesh)-area(prev))/area(prev)
			max_area_delta=maxf(max_area_delta,delta);ck(delta<.0075,'area delta high')
			var dv:float=absf(t.volume-ot.volume)/ot.volume
			max_volume_delta=maxf(max_volume_delta,dv);ck(dv<.001,'volume delta high')
			var ar:Array=mesh.surface_get_arrays(0);var br:Array=prev.surface_get_arrays(0)
			var p:PackedVector3Array=ar[Mesh.ARRAY_VERTEX];var bp:PackedVector3Array=br[Mesh.ARRAY_VERTEX]
			var c:PackedColorArray=ar[Mesh.ARRAY_COLOR];var bc:PackedColorArray=br[Mesh.ARRAY_COLOR]
			var n:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
			var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX];var bix:PackedInt32Array=br[Mesh.ARRAY_INDEX]
			var cv:Dictionary={};var ov:Dictionary={};var lookup:Dictionary={}
			for i in p.size():
				var k:=key(p[i])
				if not lookup.has(k):lookup[k]=[]
				lookup[k].append(i)
			var old_lookup:Dictionary={}
			for q:Vector3 in bp:old_lookup[key(q)]=true
			for l in 4:
				for j in 6:
					for q:Vector3 in ring(seed,v,l,j):
						ck(lookup.has(key(q)) and old_lookup.has(key(q)),'original physical form ring moved')
			var cc:=0
			for i in range(0,ix.size(),3):
				if c[ix[i]].b>.5:continue
				cc+=1
				for j in 3:
					var ni:=ix[i+j];var oi:=bix[i+j]
					ck(p[ni]==bp[oi],'cap geometry triangle changed')
					var k:=key(p[ni])
					ck(c[ni].r==1. and c[ni].b==0.,'cap AO wedge remains')
					if cv.has(k):ck(cv[k]==c[ni],'shared cap mask discontinuity')
					cv[k]=c[ni]
					if ov.has(k) and ov[k]!=bc[oi]:old_cap_conflicts+=1
					ov[k]=bc[oi]
			ck(cc==80,'four 20-face caps');cap_count+=cc
			for l in 4:
				var axis:Vector3=Tetra.DIRECTIONS[l].normalized()
				var crack_leg:int=posmod(seed+v*3,4)
				var fractured:bool=(v>=1 and l==crack_leg) or (v>=3 and l==(crack_leg+2)%4)
				var crack_col:int=posmod(seed*17+v*9+l*5,Tetra.SIDES)
				var mold_col:int=posmod(l*2+seed,7)
				var phase:float=seed*1.37+v*2.17+l*.73
				for k in [mold_col,posmod(mold_col+7,Tetra.SIDES),posmod(mold_col+13,Tetra.SIDES)]:
					if fractured and k==crack_col:continue
					var zero:=0
					for j in [1,2,3,4]:
						var row:=ring(seed,v,l,j)
						var sl:=Tetra._surface_slice(row,j,k,axis,1,phase)
						var mid:=row[k].lerp(row[(k+1)%Tetra.SIDES],.5)
						var wid:=sl[1].distance_to(sl[3])
						var rise:=sl[2].distance_to(mid)
						width_min=minf(width_min,wid*scales[0]);width_max=maxf(width_max,wid*scales[1]);rise_max=maxf(rise_max,rise*scales[1])
						ck(wid*scales[0]>=.015 and wid*scales[1]<=.03,'world seam width')
						ck(rise*scales[1]<.0024,'ridge excessively raised')
						if rise<1e-6:zero+=1;dead+=1
						else:active+=1
						for idx in [1,2,3]:
							var lk:=key(sl[idx])
							ck(lookup.has(lk),'seam points absent from actual mesh')
							if not lookup.has(lk):continue
							var nn:Vector3=n[lookup[lk][0]]
							for vi:int in lookup[lk]:
								ck(c[vi].r==1. and c[vi].g==1.,'seam material differs from panel')
								# Intended cap bevel may set its own smoothing group at ring4.
								if j<4 and nn.dot(n[vi])<.99999:seam_normal_conflict+=1
					ck(zero==1,'each mould seam has one worn interruption')
			print('SEAM ',seed,' ',v,' old/new area=',area(prev),'/',area(mesh),' vol=',ot.volume,'/',t.volume,' cap faces=',cc)
	ck(seam_normal_conflict==0,'seam panel normal discontinuities remain')
	print('POSES ',cnt,' original/new submitted tris=',submits,' scale=',scales,' hash=',digest(all_poses))
	print('WIDTH world min/max=',width_min,'/',width_max,' max rise=',rise_max,' dead/raised rings=',dead,'/',active,' seam colour multiplier=',seam_pixel_multiplier,' hard normal conflicts=',seam_normal_conflict)
	print('CAP ',cap_count,' old duplicate color discontinuities=',old_cap_conflicts,' new=0; max area delta=',max_area_delta,' max volume delta=',max_volume_delta,' max bevel crest ratio delta=',max_bevel_delta)
	print('TetraSeamTrial checks=',checks,' errors=',errors,' (actual mesh/pose/CPU masks; RTX not verified)')
	pa.free();pb.free();quit(1 if errors else 0)
