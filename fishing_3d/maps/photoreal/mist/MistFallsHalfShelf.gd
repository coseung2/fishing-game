extends RefCounted
## The native centre path uses a conservative shared rock span. Actual lane
## contact on the tilted shelf starts at a different physical height for each
## lane; the clear part of the apron must not inherit its premature kick.
## No effect on upstream, plunge, material, UV layout, other maps or water API.
const Flow:=preload("res://maps/photoreal/mist/MistFallsFlow.gd")
const LANES:=Flow.SIDES/2+1
const STRIDE:=Flow.SIDES+1
const SAMPLES:=150
const WIDTH_SAMPLES:=121
const TRANSITION_M:=.22
const CONTACT_LOW:=.175
const CONTACT_HIGH:=.61
static func _free_z(r:Dictionary,y:float)->float:
	var drop:float=maxf(r.lip_y-y,0.)
	return r.lip_z+Flow.SHOOT*(sqrt(1.05*1.05+19.62*drop)-1.05)/9.81

static func _curve_at(r:Dictionary,y:float)->Array:
	var j:int=r.begin
	while j<r.points.size()-2 and r.points[j+1].y>y:j+=1
	var f:=clampf((r.points[j].y-y)/maxf(r.points[j].y-r.points[j+1].y,.001),0.,1.)
	return [r.points[j].lerp(r.points[j+1],f),r.radii[j].lerp(r.radii[j+1],f)]

static func _contacts(r:Dictionary,walls:Array,fz:float)->Dictionary:
	var mask:=PackedFloat32Array();var scores:=PackedFloat32Array()
	var points:Array[Vector3]=[]
	mask.resize(LANES);scores.resize(LANES);points.resize(WIDTH_SAMPLES)
	var probe:=PackedFloat32Array();probe.resize(WIDTH_SAMPLES)
	var first_q:=PackedFloat32Array();first_q.resize(WIDTH_SAMPLES);first_q.fill(-1.)
	var lane_q:=PackedFloat32Array();lane_q.resize(LANES)
	var drop:float=r.lip_y+.08
	var best:=0.;var strike:=Vector3.ZERO
	var best_i:=-1
	# Sample physical altitudes and retain the first real intersection along
	# each lane. The 150 samples resolve the steep shelf and .25 m grid bias.
	for i in WIDTH_SAMPLES:
		var u:=lerpf(-.995,.995,float(i)/(WIDTH_SAMPLES-1))
		var penetration:float=-INF
		for j in SAMPLES:
			var q:=lerpf(CONTACT_LOW,CONTACT_HIGH,j/float(SAMPLES-1))
			var y:float=r.lip_y-drop*q
			var sample:=_curve_at(r,y)
			var ctr:Vector3=sample[0]
			var rad:Vector2=sample[1]
			var x:=ctr.x+u*rad.x
			var z:=Flow._exact(walls,x,y,fz,-INF)
			if not is_finite(z):continue
			var amount:=z-(_free_z(r,y)-rad.y*sqrt(maxf(0.,1.-u*u)))
			if amount>=0. and first_q[i]<0.:first_q[i]=q
			if amount>penetration:
				penetration=amount;points[i]=Vector3(x,y,z+.014)
		probe[i]=penetration if is_finite(penetration) else -9.
		if probe[i]>best:best=probe[i];strike=points[i];best_i=i
	var transitions:=PackedFloat32Array()
	var count:=0
	for i in WIDTH_SAMPLES:
		if probe[i]>=0.:count+=1
		if i>0 and (probe[i]>=0.)!=(probe[i-1]>=0.):
			var fraction:=clampf(-probe[i-1]/(probe[i]-probe[i-1]),0.,1.)
			transitions.append(lerpf(-.995,.995,(i-1+fraction)/(WIDTH_SAMPLES-1.)))
	var sx:Vector2=_curve_at(r,r.lip_y-drop*.415)[1]
	for i in LANES:
		var u:=cos(TAU*float(i)/Flow.SIDES)
		var pos:=clampf((u+.995)/1.99*(WIDTH_SAMPLES-1),0.,WIDTH_SAMPLES-1)
		var idx:=mini(floori(pos),WIDTH_SAMPLES-2)
		scores[i]=lerpf(probe[idx],probe[idx+1],pos-idx)
		# The start of the impact window follows the real discontinuity, not
		# the highest lane. The neighbouring positive sample supplies timing
		# at the wet/dry boundary; the lateral feather then limits its weight.
		var lo:float=first_q[idx];var hi:float=first_q[idx+1]
		lane_q[i]=lerpf(lo,hi,pos-idx) if lo>=0. and hi>=0. else maxf(lo,hi)
		var d:=2.
		for edge:float in transitions:d=minf(d,absf(u-edge)*sx.x)
		mask[i]=smoothstep(-TRANSITION_M*.5,TRANSITION_M*.5,d if scores[i]>=0. else -d)
	return {"weights":mask,"score":scores,"first_contact_q":lane_q,"contact_points":points,"strike":strike,"strike_i":best_i,"strength":best,"physical_count":count,"transition_u":transitions,"transition_radius":sx.x}


static func _ring_i(i:int)->int:
	var k:=i%Flow.SIDES
	return mini(k,Flow.SIDES-k)

## Reconstruct the altered strips from paired +/- ellipse sides (same u).
## Offset only the z centrelines, not x,y or front/back distance. Slope-limited
## forward travel and actual wall clearance apply only inside the shelf window.
static func apply(main:MeshInstance3D,r:Dictionary,face:Mesh,feet:Mesh,fz:float,result:Dictionary={},grid:Dictionary={},world:Node3D=null)->Dictionary:
	if main==null or main.mesh==null:return {"ok":false}
	var walls:Array=[face.generate_triangle_mesh(),feet.generate_triangle_mesh()]
	# Thousands of rays; with a `world`, read from its baked file.
	var c:Dictionary=_contacts(r,walls,fz) if world==null else world.keep('falls_contacts',func()->Dictionary: return _contacts(r,walls,fz))
	var a:=main.mesh.surface_get_arrays(0)
	var old:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var oldn:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var p:=old.duplicate()
	var colors:=PackedColorArray(a[Mesh.ARRAY_COLOR])
	var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	if p.size()!=r.points.size()*STRIDE:return {"ok":false,"reason":"Unexpected R2 hull layout"}
	var offsets:=PackedFloat32Array();offsets.resize(p.size()/STRIDE*LANES)
	var shifted:=0
	var max_move:=0.
	var max_clearance_fix:=0.
	var first_hit_q:=.415
	for hit_q:float in c.first_contact_q:
		if hit_q>=0.:first_hit_q=minf(first_hit_q,hit_q)
	var begin_fade:=minf(.235,maxf(.145,first_hit_q-.080))
	var full_fade:=minf(.325,maxf(.205,first_hit_q+.025))
	var foam_start:=minf(.235,maxf(.12,first_hit_q-.110))
	var foam_full:=minf(.325,maxf(.175,first_hit_q-.035))
	for j in range(int(r.begin)+1,r.points.size()):
		var q:float=r.depth[j]
		# Begin before the conservative route's early kick; release gradually
		# toward the unchanged plunge without an abrupt lower seam.
		var tail:=1.-smoothstep(.72,.98,q)
		var window:=smoothstep(begin_fade,full_fade,q)*tail
		var foam_window:=smoothstep(foam_start,foam_full,q)*tail
		if window<=0. and foam_window<=0.:continue
		for i in LANES:
			var contact:float=c.weights[i]
			var hit_q:float=c.first_contact_q[i]
			# Keep conservative geometry on the actually struck lanes, but delay
			# their foam until local rock contact. Geometry of the free wing
			# remains eased and conservative against exact triangle clearance.
			var onset:=.22/maxf(r.lip_y+.08,.10)
			var local_impact:=smoothstep(hit_q-onset,hit_q+onset*.45,q) if hit_q>=0. else 1.
			var free:float=1.-contact
			var foam_free:float=1.-contact*local_impact
			var k:=j*STRIDE+i
			var f:=j*STRIDE+(Flow.SIDES-i)
			colors[k].g*=1.-foam_free*foam_window
			if f!=k:colors[f].g*=1.-foam_free*foam_window
			if free<=.0001 or window<=0.:continue
			var mid:Vector3=(old[k]+old[f])*.5
			# Preserve the native rib/lip residual. The free launch path is
			# computed at the actual centre y of this paired lane.
			var proposed:=minf(0.,_free_z(r,mid.y)-r.points[j].z)*window*free
			var required:float=-INF
			for v:int in [k,f]:
				var z:=Flow._exact(walls,old[v].x,old[v].y,fz,-INF)
				if is_finite(z):
					# Never pull a currently clear vertex behind the granite.
					required=maxf(required,z+.016-old[v].z)
			var actual:=maxf(proposed,minf(required,0.))
			var prev_k:=(j-1)*STRIDE+i;var prev_f:=(j-1)*STRIDE+Flow.SIDES-i
			var prev_mid:float=(p[prev_k].z+p[prev_f].z)*.5
			var prev_old:float=(old[prev_k].z+old[prev_f].z)*.5
			var dt:float=r.time[j]-r.time[j-1]
			# Do not arrest the free stream while unwinding the shared kick.
			# Respect any naturally slower native ring near the fitted lip.
			var min_step:=minf(maxf(.0001,mid.z-prev_old),maxf(.0001,.90*Flow.SHOOT*dt))
			actual=maxf(actual,minf(prev_mid+min_step-mid.z,0.))
			offsets[j*LANES+i]=actual
			max_clearance_fix=maxf(max_clearance_fix,actual-proposed)
			for v:int in [k,f]:
				p[v].z=old[v].z+actual
			if absf(actual)>.00005:shifted+=1;max_move=maxf(max_move,absf(actual))
	# If old ring ordering produces a subtle outward slope at the shelf we
	# retain its orientation. Rebuild normals from final geometric face sums.
	var normals:=PackedVector3Array();normals.resize(p.size())
	var touched:=PackedByteArray();touched.resize(p.size())
	var old_bad:=0
	var bad_winding:=0;var degenerate:=0
	var new_bad_touched:=0
	var bad_rows:=PackedInt32Array()
	for j in range(0,indices.size(),3):
		var va:=indices[j];var vb:=indices[j+1];var vc:=indices[j+2]
		var n:Vector3=(p[vc]-p[va]).cross(p[vb]-p[va])
		if n.length_squared()<1e-15:degenerate+=1;continue
		normals[va]+=n;normals[vb]+=n;normals[vc]+=n
		if absf(p[va].z-old[va].z)>1e-7 or absf(p[vb].z-old[vb].z)>1e-7 or absf(p[vc].z-old[vc].z)>1e-7:
			touched[va]=1;touched[vb]=1;touched[vc]=1
		if (old[vc]-old[va]).cross(old[vb]-old[va]).dot(oldn[va]+oldn[vb]+oldn[vc])<0.:old_bad+=1
	# Smooth just the duplicate u=+1 seam; render retains exact native UV/indices.
	for j in r.points.size():
		var k:int=j*STRIDE
		var seam:=normals[k]+normals[k+Flow.SIDES]
		normals[k]=seam;normals[k+Flow.SIDES]=seam
		if touched[k] or touched[k+Flow.SIDES]:touched[k]=1;touched[k+Flow.SIDES]=1
	for k in normals.size():
		normals[k]=normals[k].normalized() if touched[k] and normals[k].length_squared()>1e-15 else oldn[k]
	# At the asymmetric folded edge, area-weighted sums can be dominated by
	# the wider neighbouring face. Project those few touched vertex normals
	# back into the actual face hemispheres without moving any surface.
	for sweep in 6:
		var fixed:=0
		for j in range(0,indices.size(),3):
			var va:=indices[j];var vb:=indices[j+1];var vc:=indices[j+2]
			if not (touched[va] or touched[vb] or touched[vc]):continue
			var d:Vector3=(p[vc]-p[va]).cross(p[vb]-p[va]).normalized()
			var angle:=d.dot(normals[va]+normals[vb]+normals[vc])
			if angle>=.025:continue
			var adjust:=clampf((.03-angle)/2.5,.02,.85)
			for v:int in [va,vb,vc]:
				if touched[v]:normals[v]=(normals[v]+d*adjust).normalized()
			fixed+=1
		for j in r.points.size():
			var k:int=j*STRIDE;var h:=k+Flow.SIDES
			if touched[k] or touched[h]:
				var avg:Vector3=(normals[k]+normals[h]).normalized()
				normals[k]=avg;normals[h]=avg
		if fixed==0:break
	for j in range(0,indices.size(),3):
		var va:=indices[j];var vb:=indices[j+1];var vc:=indices[j+2]
		var n:Vector3=(p[vc]-p[va]).cross(p[vb]-p[va])
		if n.dot(normals[va]+normals[vb]+normals[vc])<0.:
			bad_winding+=1
			bad_rows.append(va/STRIDE)
			if touched[va] or touched[vb] or touched[vc]:new_bad_touched+=1
	a[Mesh.ARRAY_VERTEX]=p;a[Mesh.ARRAY_NORMAL]=normals;a[Mesh.ARRAY_COLOR]=colors
	var out:=ArrayMesh.new();out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	main.mesh=out
	var diagnostics={"ok":true,"physical_lanes":c.physical_count,"total_physical_lanes":WIDTH_SAMPLES,"transition_m":TRANSITION_M,"fade_q":[begin_fade,full_fade],"transition_u":c.transition_u,"transition_radius":c.transition_radius,"score":c.score,"first_contact_q":c.first_contact_q,"contact_points":c.contact_points,"strike":c.strike,"strike_i":c.strike_i,"strength":c.strength,"shifted_pairs":shifted,"max_move_m":max_move,"clearance_correction_m":max_clearance_fix,"degenerate":degenerate,"backfacing":bad_winding,"original_backfacing":old_bad,"modified_backfacing":new_bad_touched,"backface_rows":bad_rows,"offsets":offsets,"weights":c.weights}
	# Correct the one pre-existing lateral jet/spray source to the genuine
	# intersecting half. Not a new extra emitter; no airborne second jet.
	if not result.is_empty():
		_fix_jet(result,c,r,grid,walls,fz)
	return diagnostics

static func _fix_jet(result:Dictionary,c:Dictionary,r:Dictionary,grid:Dictionary,walls:Array,fz:float)->void:
	var group:Node3D=result.nodes
	var fork:=group.get_node_or_null("MistCascade_ShelfFork") as MeshInstance3D
	var particles:=group.get_node_or_null("MistCascade_Drops") as GPUParticles3D
	var best_i:int=c.strike_i
	var hit:bool=best_i>=0 and c.strength>.025
	if hit:
		var start:Vector3=c.strike
		var best_j:int=r.begin
		for j in range(int(r.begin),r.points.size()):
			if absf(r.points[j].y-start.y)<absf(r.points[best_j].y-start.y):best_j=j
		var witness:Dictionary={"point":start,"step":best_j,"force":c.strength,"source":"main"}
		result.intercept=witness;result.ledge_hit=start
		# Reuse R2 width, time, shader and tube shape; start on actual granite.
		# If a new detached fork would cross a freely falling lane, omit it.
		if fork!=null and not grid.is_empty():
			var run:=Flow._shed(grid,r,witness)
			if not run.is_empty():
				# The jet points away from the contact shoulder, never into the
				# free right wing. Keep each centre outside exact rock triangles.
				var u:float=lerpf(-.995,.995,float(best_i)/(WIDTH_SAMPLES-1))
				var span:float=signf(u)
				for j in run.points.size():
					var pos:Vector3=run.points[j]
					var k:=mini(best_j+j,r.points.size()-1)
					pos.x=r.points[k].x+span*maxf(span*(pos.x-r.points[k].x),.035)
					var edge:=Flow._exact(walls,pos.x,pos.y,fz,-INF)
					if is_finite(edge) and j>0:pos.z=maxf(pos.z,edge+run.radii[j].y+.025)
					run.points[j]=pos
				fork.mesh=Flow._tube(run.points,run.radii,run.depth,run.time,run.kick,10,2.,walls,fz)
			else:hit=false
		else:hit=false
	if particles!=null:
		var proc:=particles.process_material as ShaderMaterial
		proc.set_shader_parameter("shelf_spray",1. if hit else 0.)
		if hit:proc.set_shader_parameter("shelf_source",c.strike-result.foot)
	if not hit and fork!=null:
		group.remove_child(fork);fork.free()
	result.has_hit=hit
