extends SceneTree
## Real Godot ArrayMesh shells, dimensions, water contact and projected
## coverage against old baked shapes. No RTX or GPU timing claim.
const P:=preload('res://maps/photoreal/CypressFloatingPlants.gd')
const OLD_LILY:=[[.356913,.348662,.302933],[.307178,.300237,.231312],[.271465,.265166,.224101]]
const OLD_DUCK:=[[.560464,.577310,.571027],[.559395,.575572,.546314],[.559179,.574993,.551783]]
var checks:=0
var fail:=0

func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		fail+=1
		if fail<30:push_error(msg)

func _initialize()->void:run.call_deferred()

# Rasterize projected upper surfaces only; overlapping leaves counted once.
# 5mm grid is adequate for macro bed coverage, not individual frond pixels.
func area(m:Mesh,kind:String)->float:
	var a:=m.surface_get_arrays(0)
	var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var f:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var hit:=PackedByteArray();hit.resize(280*280)
	var parts:Array=m.get_meta('floatparts')
	for part:Dictionary in parts:
		if part.kind!=kind:continue
		for j in range(part.first,part.first+part.indices,3):
			var v:=p[f[j]];var w:=p[f[j+1]];var q:=p[f[j+2]]
			if (q-v).cross(w-v).y<=0.:continue
			var aa:=Vector2(v.x,v.z);var bb:=Vector2(w.x,w.z);var cc:=Vector2(q.x,q.z)
			var lo:=Vector2i((minf(aa.x,minf(bb.x,cc.x))+.70)*200.,(minf(aa.y,minf(bb.y,cc.y))+.70)*200.)
			var hi:=Vector2i((maxf(aa.x,maxf(bb.x,cc.x))+.70)*200.+1.,(maxf(aa.y,maxf(bb.y,cc.y))+.70)*200.+1.)
			var sign:=signf((bb-aa).cross(cc-aa))
			for y in range(maxi(0,lo.y),mini(279,hi.y)+1):
				for x in range(maxi(0,lo.x),mini(279,hi.x)+1):
					var pt:=Vector2((x+.5)*.005-.7,(y+.5)*.005-.7)
					if sign*(bb-aa).cross(pt-aa)>=-1.e-10 and sign*(cc-bb).cross(pt-bb)>=-1.e-10 and sign*(aa-cc).cross(pt-cc)>=-1.e-10:hit[y*280+x]=1
	var count:=0
	for h in hit:count+=h
	return count*.000025

func inspect(m:Mesh,id:String,k:int,lod:int)->void:
	var a:=m.surface_get_arrays(0)
	var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV];var tang:PackedFloat32Array=a[Mesh.ARRAY_TANGENT];var f:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var parts:Array=m.get_meta('floatparts')
	ck(n.size()==p.size() and uv.size()==p.size() and tang.size()==4*p.size() and f.size()%3==0,id+' valid arrays')
	var bad:=0;var reversed:=0;var shell_bad:=0;var min_leaf:=INF;var max_leaf:=0.;var count:=0;var below:=INF;var above:=-INF
	for v in p.size():
		var t:=Vector3(tang[v*4],tang[v*4+1],tang[v*4+2])
		if not p[v].is_finite() or not n[v].is_finite() or not uv[v].is_finite() or n[v].length_squared()<.95 or not t.is_finite() or t.length_squared()<.92 or absf(tang[v*4+3])<.95:bad+=1
	for part:Dictionary in parts:
		var volume:=0.
		var edges:={}
		var welded:={}
		for j in range(part.first,part.first+part.indices,3):
			var v:=f[j];var w:=f[j+1];var q:=f[j+2]
			var cross:Vector3=(p[q]-p[v]).cross(p[w]-p[v])
			if cross.length_squared()<1.e-21 or cross.dot(n[v]+n[w]+n[q])< -1.e-11:reversed+=1
			volume+=p[v].dot(p[q].cross(p[w]))/6.
			# Face-normal seams must weld at identical physical vertices.
			var ids_:Array[int]=[]
			for ix:int in [v,w,q]:
				if not welded.has(p[ix]):welded[p[ix]]=welded.size()
				ids_.append(welded[p[ix]])
			for e:Vector2i in [Vector2i(ids_[0],ids_[1]),Vector2i(ids_[1],ids_[2]),Vector2i(ids_[2],ids_[0])]:edges[e]=int(edges.get(e,0))+1
		for e:Vector2i in edges:
			if edges[e]!=1 or edges.get(Vector2i(e.y,e.x),0)!=1:shell_bad+=1
		if volume<=0.:shell_bad+=1
		if part.kind in ['duck_mother','duck_daughter','lily_leaf']:
			var span:=0.;count+=1
			for j in range(part.start,part.start+part.vertices):
				below=minf(below,p[j].y)
				above=maxf(above,p[j].y)
				for q in range(j+1,part.start+part.vertices):
					var d:=Vector2(p[j].x-p[q].x,p[j].z-p[q].z).length()
					span=maxf(span,d)
			min_leaf=minf(min_leaf,span);max_leaf=maxf(max_leaf,span)
	ck(bad==0 and reversed==0 and shell_bad==0,'%s %d/%d closed outward finite: bad %d flip %d shell %d'%[id,k,lod,bad,reversed,shell_bad])
	if id=='duckweed' and lod<2:
		ck(count>0 and min_leaf*.85>=.00195 and max_leaf*1.35<=.00502,'metric 2–5mm duck fronds with original instance scale %.5f..%.5f'%[min_leaf*.85,max_leaf*1.35])
		ck(below*1.35+.006>-.004 and above*.85+.0078<.0045,'actual floating leaf contact, no raised chunks')
	if id=='lily':
		ck(min_leaf*.83>=.299 and max_leaf*1.22<=.501,'metric 30–50cm leaf longest dimension %.4f..%.4f'%[min_leaf*.83,max_leaf*1.22])
		ck(below*1.22+.006<.003,'actual floating pad reaches water plane')
	var observed:=area(m,'carrier' if id=='duckweed' else 'lily_leaf')
	var expected:float=OLD_DUCK[k][lod] if id=='duckweed' else OLD_LILY[k][lod]
	ck(absf(observed-expected)/expected<.17,'preserve macro covered union area '+id+' %f vs %f'%[observed,expected])
	var extent:=m.get_aabb()
	ck(maxf(absf(extent.position.x),maxf(absf(extent.end.x),maxf(absf(extent.position.z),absf(extent.end.z))))<.69,'original cast-exclusion footprint <=.69')
	print(id,' ',k,' L',lod,' tris=',f.size()/3,' leaves=',count,' leaf=',min_leaf,'..',max_leaf,' area=',observed,' old=',expected,' y=',below,'..',above)

func run()->void:
	var t:=Time.get_ticks_msec();var forms:=P.forms();print('Cypress floating shapes generation ms=',Time.get_ticks_msec()-t)
	for id in ['lily','duckweed']:
		ck(forms[id].size()==3,'3 variants unchanged')
		for k in 3:
			var prev:=999999
			for lod in 3:
				var m:Mesh=forms[id][k][lod]
				var count:int=m.surface_get_array_index_len(0)/3
				ck(count<prev and count>100,'authored LOD triangle budget')
				prev=count
				inspect(m,id,k,lod)
	print('CYPRESS_FLOATING_PLANTS: ',checks-fail,'/',checks,' checks; failures ',fail)
	quit(int(fail>0))
