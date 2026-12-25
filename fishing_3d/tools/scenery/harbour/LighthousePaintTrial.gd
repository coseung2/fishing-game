extends SceneTree
const NewMap=preload('res://maps/EstuaryBreakwater.gd')
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr(msg)
func digest(v:Variant)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(v))
	return h.finish().hex_encode()
func fetch_old()->GDScript:
	var s:=GDScript.new()
	s.source_code=FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])
	check(s.reload()==OK,'original script compile')
	return s
func inspect(w,at:Vector3,body:Color,expect_new:bool)->Dictionary:
	w.scanned=true
	w.enable_private_construction_rng()
	w._construction_rng.seed=61923
	var rng:int=w._construction_rng.state
	w.lighthouse(at,body)
	check(w._construction_rng.state==rng,'construction RNG')
	var rows:Array=[]
	var mats:=0
	var paint_count:=0
	var bodies:=0
	for n in w.get_children():
		if n is MeshInstance3D:
			var surfaces:Array=[]
			for k in n.mesh.get_surface_count():surfaces.append(digest(n.mesh.surface_get_arrays(k)))
			rows.append([n.transform,surfaces])
			mats+=1
			var m:Material=n.material_override
			if m is ShaderMaterial and m.shader.resource_path.ends_with('HarbourLightPaint.gdshader'):
				paint_count+=1
				check(m.get_shader_parameter('anchor')==at,'paint anchor')
				var color:Color=m.get_shader_parameter('pigment')
				check(color==Color('b9b7b1') or color==Color('8e1509'),'unexpected pigment')
				check(not m.shader.code.contains('EMISSION') and not m.shader.code.contains('ALPHA='),'opaque nonemissive')
				check(m.shader.code.contains('9.87-wp.y') and m.shader.code.contains('14.'),'rail runoff bounded')
		elif n is CollisionObject3D:
			bodies+=1
			var shapes:Array=[]
			for c in n.get_children():
				if c is CollisionShape3D:
					shapes.append([c.transform,c.shape.size if c.shape is BoxShape3D else c.shape.get_class()])
			rows.append([n.transform,shapes])
	check(mats>=8 and bodies==2 and w._beacons.size()==1,'lighthouse geometry/colliders/beacon count')
	check(paint_count==3 if expect_new else paint_count==0,'only specified paint surfaces')
	return {'geometry':digest(rows),'beacon':w._beacons[0].transform,'mesh_count':mats,'bodies':bodies,'paint_count':paint_count}
func run()->void:
	var old_script:=fetch_old()
	for row:Array in [[Vector3(0.,2.,-56.),Color('c8352d')],[Vector3(39.7,2.,-31.),Color('f2efe8')]]:
		var old=old_script.new()
		var fresh=NewMap.new()
		var a:=inspect(old,row[0],row[1],false)
		var b:=inspect(fresh,row[0],row[1],true)
		for k:String in ['geometry','beacon','mesh_count','bodies']:check(a[k]==b[k],'lighthouse exact '+k)
		print('LIGHTHOUSE ',row[0],' original=',a,' candidate=',b)
		for w in [old,fresh]:
			for n in [w.sun,w.reflection,w.mirror]:
				if is_instance_valid(n) and n.get_parent()==null:n.free()
		old.free()
		fresh.free()
	print('LighthousePaintTrial checks=',checks,' failures=',failures,' (CPU headless; GPU/RTX pending)')
	quit(1 if failures else 0)
