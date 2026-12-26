extends SceneTree
## Inputs: actual Godot-imported GLB/textures and the map's own terrain,
## constructor, kapok and cast data. Headless cannot approve PBR or the mirror.
const G:=preload("res://maps/photoreal/AmazonGround.gd")
const PLACES:=preload("res://maps/MapCatalog.gd")
var tested:=0
var failed:=0
var surface_faces:=0
var bad_geom:=0
var min_volume:=INF
var shader_count:=0

func check(ok:bool,label:String) -> void:
	tested+=1
	if ok:return
	failed+=1
	if failed<17:push_error(label)
func _initialize() -> void:call_deferred("_trial")
func _finger(w,points:Array) -> Array:
	var out:=[w.spawn(),w.reset_point(),w.walk_radius,w._construction_rng.state,var_to_bytes(w._trunks)]
	for p:Vector2 in points:
		out.append([w.height(p.x,p.y),w.drawn_height(p.x,p.y),w.shore(p.x,p.y),w.on_dock(p.x,p.y),w.cast_blocked(Vector3(p.x,0.,p.y)),w.ground_color(p.x,p.y)])
	return out
func _triangles(mesh:Mesh) -> int:return int(mesh.surface_get_array_index_len(0)/3.)
func _solid(mesh:Mesh,label:String) -> void:
	var a:=mesh.surface_get_arrays(0)
	var vertex:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var index:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var norm:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var remap:=PackedInt32Array()
	var by_position:={}
	for v:Vector3 in vertex:
		if not by_position.has(v):by_position[v]=by_position.size()
		remap.append(by_position[v])
	var edges:={};var balance:={};var volume:=0.;var degenerate:=0;var normal_bad:=0
	for i in range(0,index.size(),3):
		var ia:=index[i];var ib:=index[i+1];var ic:=index[i+2]
		var p:=vertex[ia];var b:=vertex[ib];var c:=vertex[ic]
		# Godot imports glTF with clockwise fronts (c-a)x(b-a).
		var cross_=(c-p).cross(b-p)
		if cross_.length_squared()<1.e-26:degenerate+=1
		if minf(cross_.dot(norm[ia]),minf(cross_.dot(norm[ib]),cross_.dot(norm[ic])))<=0.:normal_bad+=1
		volume-=p.dot(b.cross(c))/6.
		var ids:=Vector3i(remap[ia],remap[ib],remap[ic])
		for j in 3:
			var v:=ids[j];var w:=ids[(j+1)%3]
			var edge:=Vector2i(mini(v,w),maxi(v,w))
			edges[edge]=int(edges.get(edge,0))+1
			balance[edge]=int(balance.get(edge,0))+(1 if v<w else -1)
	var bad:=0
	for edge:Vector2i in edges:
		if edges[edge]!=2 or balance[edge]!=0:bad+=1
	var holes:=int(round((2.-(by_position.size()-edges.size()+index.size()/3.))*.5))
	# Perforations are real on every shelf LOD, not painted circles.
	if label.begins_with("laje"):check(holes>=1,label+": no through-hole")
	check(bad==0 and degenerate==0 and normal_bad==0 and volume>1.e-12,"%s: bad_edges=%d degenerate=%d inward_shading=%d volume=%.12f"%[label,bad,degenerate,normal_bad,volume])
	surface_faces+=int(index.size()/3.)
	bad_geom+=bad+degenerate+normal_bad
	min_volume=minf(min_volume,volume)
func _uniforms(stem:String,names:Array)->void:
	var shader:Shader=load(G.A+stem+".gdshader")
	var uniforms:={}
	for el:Dictionary in shader.get_shader_uniform_list(false):uniforms[str(el.name)]=true
	for u:String in names:check(uniforms.has(u),stem+" missing compiled uniform "+u)
	check("render_mode cull_back;" in shader.code,stem+" changed face culling")
	shader_count+=1
func _trial() -> void:
	var w=PLACES.create("amazon_blackwater")
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=true;w._seed_construction(6015);w.noise.seed=811;w.noise.frequency=.05
	w.look=JSON.parse_string(FileAccess.get_file_as_string("res://maps/photoreal/amazon_blackwater.json"))
	# The exact existing terrain inputs, called below the optional hook (so this
	# test is equally meaningful before and after core integration).
	w.ground(230,1.15,preload('res://assets/materials/brown_mud_leaves_01_diff.webp'),preload('res://assets/materials/brown_mud_leaves_01_nor.webp'),.22,.6,
		[preload('res://assets/materials/bicolour_gravel_diff.webp'),preload('res://assets/materials/bicolour_gravel_nor.webp'),.55,1.75])
	var points:=[Vector2(.6,12.6),Vector2(1.,31.),Vector2(-24.,44.),Vector2(-14.,23.),Vector2(32.,27.),Vector2(-46.,4.),Vector2(0.,-28.),Vector2(36.,-89.),Vector2(64.,-46.)]
	var before:=_finger(w,points)
	var mapmesh:Mesh=w._land.mesh
	var original:=var_to_bytes(mapmesh.surface_get_arrays(0))
	var original_body:int=w.find_children("*","CollisionObject3D",true,false).size()
	var src:=mapmesh.surface_get_arrays(0)
	var v:PackedVector3Array=src[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=src[Mesh.ARRAY_INDEX]
	var down:=0
	for k in range(0,ix.size(),3):
		if (v[ix[k+2]]-v[ix[k]]).cross(v[ix[k+1]]-v[ix[k]]).y<=0.:down+=1
	check(down==0 and ix.size()==230*230*6,"coarse bed backface on cull_back")
	w.scanned=false
	check(G.lay(w,w._land)==null and w.get_node_or_null("NegroBank")==null,"protected tier changed")
	w.scanned=true
	var plan:=G.layout(w)
	check(var_to_bytes(plan)==var_to_bytes(G.layout(w)),"nondeterministic scatter")
	check(plan.feet.size()==12 and plan.laje.size()==10,"known pile/shelf placements")
	var below:=0;var above:=0
	for kind:String in ["laje","stone","leaf","sedge"]:
		for rec:Array in plan[kind]:
			var at:Vector3=rec[1].origin;var p:=Vector2(at.x,at.z)
			check(G._keep(w,p) and absf(at.y-float(w.drawn_height(p.x,p.y)))<.0001,"detached placement "+kind)
			if kind in ["laje","stone"]:
				check(at.z<0. or absf(at.x)>16.,"intruding into the clear south cast")
				if at.y>0.:above+=1
				else:below+=1
	check(above>=12 and below>=12,"no dry-wet transition observed")
	check(plan.stone.size()<240 and plan.leaf.size()<400 and plan.sedge.size()<108,"small-batch budget")
	var holder=G.lay(w,w._land)
	if holder==null:
		check(false,"native sources not present");w.free();quit(1);return
	check(_finger(w,points)==before and original_body==w.find_children("*","CollisionObject3D",true,false).size() and original==var_to_bytes(w._land.mesh.surface_get_arrays(0)),"logical ground/cast/RNG/mesh changed")
	check(G.lay(w,w._land)==holder,"double-install changed bank scene")
	var skin=w.get_node("NegroScannedGround")
	check(skin.get_child_count()==2,"two scan levels")
	var spacing:float=skin.get_child(0).mesh.size.x/(skin.get_child(0).mesh.subdivide_width+1.)
	check(absf(spacing-.0208333333)<1.e-8,"2cm ground grid")
	var gate=holder.get_node("NearBankBudget")
	check(gate.needed(Vector2(.6,12.6))==Vector2i(0,1) and gate.needed(Vector2(0,-31))==Vector2i.ZERO,"river/cast view submits dense hidden mesh")
	check(gate.needed(Vector2(17.,w.zb(17.)+.7))==Vector2i.ONE and gate.needed(Vector2(64.,-46.))==Vector2i.ONE,"sand or island lost its relief")
	check(gate.needed(Vector2(131.,91.))==Vector2i.ZERO,"outer edge out-of-range")
	var soil:ShaderMaterial=w._land.material_override
	for pair:Array in [["alt_height",2048],["main_height",1024],["sand_colour",2048],["sand_normal",2048],["sand_arm",2048],["drift_colour",512],["mud_colour",2048]]:
		var tex:Texture2D=soil.get_shader_parameter(pair[0])
		check(tex!=null and tex.get_width()==pair[1],"missing original scan "+pair[0])
	check(is_equal_approx(float(soil.get_shader_parameter("main_scale")),1./2.35) and is_equal_approx(float(soil.get_shader_parameter("alt_scale")),1./30.),"scan scale in metres")
	check(soil.get_shader_parameter("lift")==Vector2(.043,.038),"vertical art amplitudes")
	for p:Vector2 in plan.feet:check(skin.heaped(p.x,p.y)>.015,"missed stilt grounding: "+str(p))
	_uniforms("NegroSoil",["ground_shape","mud_colour","sand_colour","drift_colour","swash","mirror_level"])
	_uniforms("LajeStone",["ground_shape","face_colour","face_normal","face_arm","mirror_level","dry_specular"])
	_uniforms("StrandLeaf",["ground_shape","debris","live_sedge","mirror_level"])
	var draw_ct:=0;var near_tris:=0;var nd:=0;var nmesh:=0
	var table:=G._mesh_table()
	for kind:String in ["laje","chip","leaf","sedge"]:
		var expected:int={"laje":4,"chip":4,"leaf":6,"sedge":3}[kind]
		check(table[kind].size()==expected,"missing native "+kind+" parts")
		for form:int in table[kind].size():
			var last:=100000
			for l:int in table[kind][form].size():
				var m:Mesh=table[kind][form][l]
				var tri:=_triangles(m)
				check(tri<last and tri>20 and m.get_aabb().size.y>.003,"bad mesh LOD "+kind)
				last=tri;nmesh+=1
				_solid(m,"%s%d_%d"%[kind,form,l])
		for draw:MultiMeshInstance3D in holder.find_children(kind+"_*","MultiMeshInstance3D",false,false):
			nd+=1
			var mm:MultiMesh=draw.multimesh
			var eye:=Vector3(.6,2.56,12.6)
			var distance:=eye.distance_to(draw.position)
			if distance>=draw.visibility_range_begin and distance<draw.visibility_range_end:
				draw_ct+=1;near_tris+=mm.instance_count*_triangles(mm.mesh)
			check(draw.layers==(1 if kind in ["laje","sedge"] else 4),"wrong mirror layer "+kind)
	check(nmesh==38 and surface_faces>=59000 and surface_faces<61000,"mesh library coverage")
	check(draw_ct>0 and draw_ct<=105 and near_tris<=120000,"spawn geometry budget")
	# Use the original map's forest in this check. The caller consumed no
	# forest RNG, and the helper is checked independently *after* the forest.
	w.forest()
	var snap:=_finger(w,points);var count:int=w.find_children("*","CollisionObject3D",true,false).size()
	var marks:=G.root_contacts(w,w._trunks)
	check(marks.drowned==70 and marks.buttress==7 and marks.inside_foot_map>6,"actual roots/piles missing: "+str(marks))
	check(snap==_finger(w,points) and count==w.find_children("*","CollisionObject3D",true,false).size(),"root contact altered game state")
	# The consolidated photoreal tree publishes actual seven ground locations.
	# Deliberately use spots away from legacy geometry to verify this route.
	var tips:=PackedVector3Array()
	for i in 7:
		var p:=G.KAPOK+Vector2.from_angle(i*TAU/7.+.14)*7.9
		tips.append(Vector3(p.x,w.drawn_height(p.x,p.y),p.y))
	w.set_meta("amazon_kapok_root_tips",tips)
	var redirected:=G.root_contacts(w,w._trunks)
	check(redirected.buttress==7,"combined tree seven-tip interface")
	for tip:Vector3 in tips:check(skin.heaped(tip.x,tip.z)>.015,"new consolidated root tip missed")
	check(snap==_finger(w,points),"combined tree contact mutated gameplay")
	print("AMAZON_GROUND checks=%d failed=%d spacing_mm=%.3f shelves=%d chips=%d leaves=%d sedges=%d shoreline_dry/wet=%d/%d piles=%d roots=%s meshes=%d triangles_all_lods=%d bad_edges=%d min_volume=%.12f shaders=%d lod_nodes=%d spawn_distance_batches/triangles=%d/%d"%[tested,failed,spacing*1000.,plan.laje.size(),plan.stone.size(),plan.leaf.size(),plan.sedge.size(),above,below,plan.feet.size(),str(marks),nmesh,surface_faces,bad_geom,min_volume,shader_count,nd,draw_ct,near_tris])
	w.free();quit(1 if failed else 0)
