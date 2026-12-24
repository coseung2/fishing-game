extends SceneTree
## Import once, then --headless --path fishing_3d --script res://tools/scenery/fuji/props/verify.gd.
## This is a mesh/finish smoke test, not a photograph, hardware benchmark or walk/cast sign-off.
const Kit := preload('res://assets/photoreal/fuji/props/FujiWaterfront.gd')
const BOUNDS := {
	&'lantern': [Vector3(.95,2.2,.95),Vector3(1.02,2.27,1.02)],
	&'torii': [Vector3(7.55,7.22,.6),Vector3(7.76,7.35,.75)],
	&'shrine': [Vector3(3.42,3.49,2.9),Vector3(3.53,3.60,3.08)],
	&'bridge': [Vector3(2.59,6.75,19.97),Vector3(2.70,6.95,20.10)],
	&'pier': [Vector3(2.16,3.49,11.96),Vector3(2.25,3.57,12.03)],
	&'rowboat': [Vector3(1.58,.78,3.65),Vector3(1.66,.86,3.73)]
}
var failures: Array[String] = []
var checks := 0

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok: failures.append(note)

func _initialize() -> void:
	call_deferred('run')

func run() -> void:
	var kit := Kit.new()
	var scene := Node3D.new()
	root.add_child(scene)
	var triangles := 0
	for kind in Kit.KINDS:
		var a := kit.place(scene,kind,Vector3(-1,.7,2),.47)
		var b := kit.place(scene,kind,Vector3(1,1.2,-4),-.11)
		check(a.mesh == b.mesh, '%s resource instance reuse' % kind)
		check(a.position.is_equal_approx(Vector3(-1,.7,2)) and absf(a.rotation.y-.47)<.0001, '%s location yaw' % kind)
		check(a.get_child_count()==0 and a.find_children('*','CollisionObject3D',true,false).is_empty(), '%s render-only' % kind)
		var mesh := a.mesh as ArrayMesh
		check(mesh.shadow_mesh!=null,'%s imported shadow mesh' % kind)
		var ext: Vector3 = mesh.get_aabb().size
		var lo: Vector3 = BOUNDS[kind][0]
		var hi: Vector3 = BOUNDS[kind][1]
		check(ext.x>=lo.x and ext.y>=lo.y and ext.z>=lo.z and ext.x<=hi.x and ext.y<=hi.y and ext.z<=hi.z,
				'%s metre limits %s' % [kind,ext])
		if kind==&'rowboat':
			# Every allowed mooring yaw, conservative full AABB against
			# deck edge. Original random draws and game cast checks stay.
			for i in 21:
				var yaw:=PI*.5-.1+i*.01
				var rotated:=Transform3D(Basis(Vector3.UP,yaw),Vector3.ZERO)*mesh.get_aabb()
				check(3.20-1.11-maxf(-rotated.position.x,rotated.end.x)>.12,"rowboat overlaps pier at allowed yaw")
		var local_tris := 0
		for i in mesh.get_surface_count():
			var data := mesh.surface_get_arrays(i)
			var pos: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var nor: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
			var tex: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
			var tanarr: PackedFloat32Array = data[Mesh.ARRAY_TANGENT]
			var idx: PackedInt32Array = data[Mesh.ARRAY_INDEX]
			var mat := a.get_surface_override_material(i) as ShaderMaterial
			check(pos.size()>0 and idx.size()%3==0 and tex.size()==pos.size() and nor.size()==pos.size()
				and tanarr.size()==pos.size()*4,'%s slot %d position, index, uv, normal, tangents' % [kind,i])
			check(mat != null and mat == b.get_surface_override_material(i), '%s shared mounted finish %d' % [kind,i])
			if mat == null: continue
			for path in ['grain','relief','arm']:
				var img := mat.get_shader_parameter(path) as Texture2D
				check(img!=null and img.get_width() >= 1024 and img.get_height() >= 1024,'%s material scan %d/%s' % [kind,i,path])
			var nbad := 0
			var degenerate := 0
			var bad_tangent := 0
			var inward := 0
			for j in range(0,idx.size(),3):
				var a0 := idx[j]
				var a1 := idx[j+1]
				var a2 := idx[j+2]
				var geometric := (pos[a2]-pos[a0]).cross(pos[a1]-pos[a0])
				# 16-bit position quantization applies after import; micro-bevels at the waterline still need an actual area.
				if geometric.length_squared() < 1.0e-20: degenerate += 1
				if geometric.dot(nor[a0]+nor[a1]+nor[a2]) < -1.0e-10: inward += 1
			for j in nor.size():
				if not nor[j].is_finite() or nor[j].length_squared()<.95 or not tex[j].is_finite(): nbad += 1
				var tangent := Vector3(tanarr[j*4],tanarr[j*4+1],tanarr[j*4+2])
				if not tangent.is_finite() or tangent.length_squared()<.93 or absf(tanarr[j*4+3])<.95: bad_tangent+=1
			check(inward==0 and nbad==0 and bad_tangent==0 and degenerate==0,'%s slot %d normals=%d tangents=%d backwards=%d collapsed=%d' % [kind,i,nbad,bad_tangent,inward,degenerate])
			local_tris += idx.size()/3
		triangles += local_tris
		print('%s %d tris, %d material slots, bounds %s' % [kind,local_tris,mesh.get_surface_count(),ext])
	scene.free()
	for e in failures: push_error(e)
	print('Fuji waterfront: %d/%d checks, %d triangles across unique meshes.' % [checks-failures.size(),checks,triangles])
	quit(1 if not failures.is_empty() else 0)
