extends SceneTree
## Run after Godot 4.6.1 --headless --editor --import.
## Loader/ArrayMesh validation only. Not an in-game RTX visual approval.
const DIR = "res://assets/photoreal/cypress/trees/"
const NAMES = ["l0","l1","l2","l3","shade"]
# The largest each form is planted (CypressTrees._allowed: 1.6 over its
# OAK_REACH, the last one capped by the tallest oak, 13 m), and how far its buried tips may then reach.
const MOST = [1.4705,1.6066,1.7649]
const REACH_M = 2.51
var checks:=0
var failures:=0
func ck(value:bool, label:String)->void:
    checks+=1
    if not value:
        failures+=1
        printerr("FAIL "+label)
func model(id:String)->Node:
    var ps:=ResourceLoader.load(DIR+id+".glb","PackedScene") as PackedScene
    ck(ps!=null,"real import "+id)
    return ps.instantiate() if ps else null
func tri(m:ArrayMesh)->int:
    var n:=0
    for s in m.get_surface_count():n+=m.surface_get_array_index_len(s)/3
    return n
func _initialize()->void:call_deferred("go")
func go()->void:
    var source:=model("water_oak")
    if source==null:quit(1);return
    var report=[]
    for var_id in 3:
        var tree:=model("water_oak_root%d"%var_id)
        if not tree:continue
        ck(tree.transform==source.transform,"root origin")
        var row=[]
        for name_:String in NAMES:
            var bn:=source.find_child(name_,true,false) as MeshInstance3D
            var an:=tree.find_child(name_,true,false) as MeshInstance3D
            ck(an!=null and bn!=null,"node "+name_)
            if an==null or bn==null:continue
            var m:=an.mesh as ArrayMesh
            var src:=bn.mesh as ArrayMesh
            ck(m!=null,"mesh")
            ck(an.transform==bn.transform,"node transform")
            ck(src.get_surface_count()==m.get_surface_count(),"surface count")
            ck(src.get_aabb().is_equal_approx(m.get_aabb()),"AABB including height/origin")
            if name_=="l2" or name_=="l3":ck(tri(m)<=1.2*tri(src),"LOD budget")
            for s in m.get_surface_count():
                ck(m.surface_get_material(s).resource_name==src.surface_get_material(s).resource_name,"material name")
                var ar:=m.surface_get_arrays(s)
                var orig:=src.surface_get_arrays(s)
                if s>0:
                    for ch in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX]:
                        ck(ar[ch]==orig[ch],"imported foliage/moss array "+str([var_id,name_,s,ch]))
                    continue
                var ps:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
                var ns:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
                var uv:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV]
                var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
                var tt:PackedFloat32Array=ar[Mesh.ARRAY_TANGENT]
                ck(ns.size()==ps.size() and uv.size()==ps.size() and (tt.size()==ps.size()*4),"PBR channels")
                var nbad:=0
                var tbad:=0
                var reverse:=0
                var flat:=0
                var bound:=0.0
                var cnt:=0
                for k in ps.size():
                    var p:=ps[k]
                    if p.y>=1.46:continue
                    cnt+=1
                    bound=maxf(bound,Vector2(p.x,p.z).length())
                    if not p.is_finite() or not ns[k].is_finite() or absf(ns[k].length()-1.)>.003:nbad+=1
                    if not tt.is_empty():
                        var t:=Vector3(tt[4*k],tt[4*k+1],tt[4*k+2])
                        if not t.is_finite() or absf(t.length()-1.)>.004 or absf(t.dot(ns[k]))>.006:tbad+=1
                for k in range(0,ix.size(),3):
                    var a:=ix[k];var b:=ix[k+1];var c:=ix[k+2]
                    if maxf(ps[a].y,maxf(ps[b].y,ps[c].y))>=1.46:continue
                    var normal:=(ps[c]-ps[a]).cross(ps[b]-ps[a])
                    if normal.length_squared()<1e-14:flat+=1
                    elif normal.dot(ns[a]+ns[b]+ns[c])<=0.:reverse+=1
                ck(flat==0 and reverse==0,"lower triangles CW, nondegenerate "+str([var_id,name_,flat,reverse]))
                ck(nbad==0 and tbad==0,"lower normals/tangents "+str([var_id,name_,nbad,tbad]))
                ck(bound*MOST[var_id]<=REACH_M,"footprint "+str([var_id,name_,bound*MOST[var_id]]))
                row.append({"lod":name_,"tris":tri(m),"base_vertices":cnt,"radius":bound,"reverse":reverse,"degenerate":flat,"tangent_bad":tbad})
        tree.free()
        report.append(row)
    source.free()
    print("WATER_OAK_ROOT_IMPORT ",JSON.stringify({"checks":checks,"failures":failures,"variants":report}))
    quit(1 if failures else 0)
