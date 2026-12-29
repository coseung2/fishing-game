extends "res://tools/CheckedTree.gd"
## Rebuild both modes from all four actual baked island recipes. The
## expanded triangle streams (other than normal/tangent) must stay identical.
const B=preload("res://maps/Baked.gd")
const S=preload("res://maps/photoreal/CasimbuIslandShrubs.gd")
var failures:=0
var checks:=0

func _initialize() -> void: _run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		print("FAIL ",label)

func remake(row:Dictionary,smooth:bool)->Dictionary:
	var wood:=S._surface();var leaves:=S._surface()
	var stats:Array=[]
	for one:Dictionary in row.stats:
		stats.append(S.plant(wood,leaves,one.recipe,row.offset) if smooth else S.plant(wood,leaves,one.recipe,row.offset,false))
	wood.index();wood.generate_tangents()
	var leaf:Array=S._finish(leaves).surface_get_arrays(0)
	return {"wood":wood.commit_to_arrays(),"leaf":leaf,"stats":stats,"lods":S._lods(leaf[Mesh.ARRAY_INDEX])}

func compare(a:Array,b:Array,ai:PackedInt32Array,bi:PackedInt32Array)->bool:
	if ai.size()!=bi.size():return false
	for m:int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_COLOR]:
		var old:Variant=a[m];var new:Variant=b[m]
		for i in ai.size():
			if old[ai[i]]!=new[bi[i]]:return false
	return true

func outward(a:Array)->bool:
	var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	for i in range(0,ix.size(),3):
		var face:Vector3=(p[ix[i+2]]-p[ix[i]]).cross(p[ix[i+1]]-p[ix[i]]).normalized()
		for j in range(i,i+3):
			if face.dot(n[ix[j]])<=0.:return false
	return true

func boundaries(a:Array)->bool:
	var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var tangent:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
	for i in range(0,ix.size(),24):
		var sectors:Dictionary={}
		for off in [0,6,12,18]:
			var used:Dictionary={}
			for j in range(i+off,i+off+6):
				used[ix[j]]=true
			if used.size()!=4:return false
			for j:int in used:
				if sectors.has(j):return false
				sectors[j]=true
	for i in ns.size():
		var t:=Vector3(tangent[4*i],tangent[4*i+1],tangent[4*i+2])
		if not t.is_finite() or absf(t.dot(ns[i]))>.01 or absf(t.length()-1.)>.01 or absf(absf(tangent[4*i+3])-1.)>.01:return false
	return true

func _run()->void:
	var parts:=B.read("casimbu_riffle")
	check(parts.has("crevice_shrubs_0"),"official island fixture")
	var rows:Array=parts.get("crevice_shrubs_0",[])
	check(rows.size()==4,"four islands")
	var old_verts:=0;var new_verts:=0
	for row:Dictionary in rows:
		var t:=Time.get_ticks_msec()
		var a:=remake(row,false)
		var old_ms:=Time.get_ticks_msec()-t
		t=Time.get_ticks_msec()
		var b:=remake(row,true)
		var new_ms:=Time.get_ticks_msec()-t
		var av:Array=a.leaf;var bv:Array=b.leaf
		var ai:PackedInt32Array=av[Mesh.ARRAY_INDEX];var bi:PackedInt32Array=bv[Mesh.ARRAY_INDEX]
		var id:int=row.island
		check(var_to_bytes(a.wood)==var_to_bytes(b.wood),"identical stem and root arrays "+str(id))
		check(var_to_bytes(a.stats)==var_to_bytes(b.stats),"unchanged RNG/plant stats "+str(id))
		check(compare(av,bv,ai,bi),"full expanded position/UV/color/winding "+str(id))
		check(b.lods.keys()==a.lods.keys(),"same LOD levels "+str(id))
		for k in a.lods:check(compare(av,bv,a.lods[k],b.lods[k]),"LOD expanded geometry "+str([id,k]))
		check(boundaries(bv),"exact four per-sector vertices, hard seam and valid tangents "+str(id))
		check(outward(bv),"all triangle corners retain outward normals "+str(id))
		var ac:int=av[Mesh.ARRAY_VERTEX].size();var bc:int=bv[Mesh.ARRAY_VERTEX].size()
		check(ac*2==bc*3,"one-third vertex reduction "+str(id))
		old_verts+=ac;new_verts+=bc
		print("ISLAND_NORMALS ",id," ",ac," ",bc," index=",ai.size()," build_ms=",old_ms,"/",new_ms)

	print("CASIMBU_SHRUB_NORMALS ", "PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," vertices=",old_verts,"/",new_verts)
	quit(0 if failures==0 else 1)
