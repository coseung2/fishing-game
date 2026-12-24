extends SceneTree
## Actual source geometry A/B, same world/poses and exact previous module
## supplied as script argument. Rendering/WaterBlocks runtime remains separate.
class Quick extends "res://maps/CasimbuRiffle.gd":
	func build():
		Props.bind_place(self,PAINTS)
		_seed_construction(52817)
		# The dry-season trade wind blows down the river in the afternoon.
		set_wind(Vector2(-.3,1.0),.35)
		terrain()
		weather({
			'horizon':Vector3(.84,.88,.9),'zenith':Vector3(.22,.47,.8),
			'cloud_light':Vector3(1,1,.99),'cloud_dark':Vector3(.7,.74,.8),'cover':Vector2(.52,.78),
			'ambient':Color('cfd8c8'),'ambient_energy':.82,
			'fog':.0036,'fog_sky':.3,'fog_color':Color('c6d0c6'),'sun_scatter':.1,
			'sun_angle':Vector3(-40,124,0),'sun_color':Color('ffe2b6'),'sun_energy':2.1,
			'deep':Vector3(.02,.1,.115),'shallow':Vector3(.07,.21,.2),
			'reflect_far':Vector3(.9,.94,.92),'reflect_near':Vector3(.78,.86,.82),
			'murk':1.2,'clarity':1.9,'flow':Vector2(0,.3),'water_size':220.0,
			'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.05,'white':6.0,'bloom':.2,
		})
		pedral()
		shelf()
		rapids()
		Props.release()

const Bed=preload("res://maps/photoreal/CasimbuRapidsBed.gd")
var checks:=0
var failures:=0
func ck(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("LANDFORM_FAIL ",why)
func _initialize()->void:run.call_deferred()
func stats(d:Dictionary)->Dictionary:
	var nx:int=d.nx
	var nz:int=d.nz
	var mask:=PackedByteArray()
	mask.resize(nx*nz)
	var plates:=0
	var rocks:=0
	for i in d.top.size():
		var p:Vector3=d.top[i]
		if p.z>=-21. or p.z<=Bed.Z0+.5:continue
		if p.y>.025 and p.y>=d.rocks[i]-.001:
			plates+=1
			mask[i]=1
		elif d.rocks[i]>.025:
			rocks+=1
	var largest:=0
	var components:=0
	var sizes:Array[int]=[]
	for i in mask.size():
		if mask[i]==0:continue
		components+=1
		var walk:=PackedInt32Array([i])
		mask[i]=0
		var cursor:=0
		while cursor<walk.size():
			var at:=walk[cursor];cursor+=1
			var x:=at%nx
			var z:=at/nx
			for off in [Vector2i(-1,0),Vector2i(1,0),Vector2i(0,-1),Vector2i(0,1)]:
				var xx:int=x+off.x
				var zz:int=z+off.y
				if xx<0 or xx>=nx or zz<0 or zz>=nz:continue
				var n:=zz*nx+xx
				if mask[n]==0:continue
				mask[n]=0;walk.append(n)
		largest=maxi(largest,walk.size())
		sizes.append(walk.size())
	sizes.sort()
	var major:=0
	for i in range(maxi(0,sizes.size()-4),sizes.size()):major+=sizes[i]
	return {"plate_cells":plates,"round_top_cells":rocks,"largest_plate":largest,"major_plate_cells":major,"components":components,"sizes":sizes}
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():quit(2);return
	var old_script:=GDScript.new()
	old_script.source_code=FileAccess.get_file_as_string(args[0])
	if old_script.reload()!=OK:quit(2);return
	var w=Quick.new()
	w.place_id="casimbu_riffle"
	w.enable_private_construction_rng()
	w.scanned=true
	w.make()
	var node:=w.get_node_or_null("CasimbuRapidsRockBed") as MeshInstance3D
	ck(node!=null,"actual candidate bed")
	if node==null:w.free();quit(1);return
	var d:Dictionary=node.get_meta("rapids_bed_geometry")
	var old:Dictionary=old_script.call("geometry",w,d.source)
	ck(old.valid,"exact original geometry works on same source")
	if not old.valid:w.free();quit(1);return
	for key in ["mask","routes","raw","base","original","nx","nz","dx","dz","x0"]:ck(d[key]==old[key],"same "+key)
	var cast_change:=0
	var dry_intrusion:=0
	for i in d.top.size():
		var p:Vector3=d.top[i]
		var old_top:=maxf(old.top[i].y,old.rocks[i])
		var new_top:=maxf(p.y,d.rocks[i])
		if p.z>=-19.:
			if absf(p.y-old.top[i].y)>.00001 or d.rocks[i]!=old.rocks[i]:cast_change+=1
		if maxf(d.raw[i],d.base[i])>=-w.wade-.075 and new_top>old_top+.005:dry_intrusion+=1
	ck(cast_change==0,"no new changed geometry in castable reach")
	ck(dry_intrusion==0,"no new protrusion onto reachable original ground")
	ck(d.movement.settled>0,"actual original round shoulder settlement")
	for row in d.movement.settled_rows:ck(row.new_top<=row.old_top+.0001,"settled original rock not raised")
	var before:=stats(old)
	var after:=stats(d)
	ck(after.plate_cells>before.plate_cells,"greater exposed continuous plate area")
	ck(after.round_top_cells<before.round_top_cells,"fewer round top cells")
	ck(after.largest_plate>=before.largest_plate,"largest connected plate retained")
	ck(after.major_plate_cells>before.major_plate_cells*1.35,"greater connected area across four major lane-separated plates")
	print("LANDFORM A/B ",before," -> ",after," settled=",d.movement.settled," cast_change=",cast_change," dry_intrusion=",dry_intrusion)
	print("LANDFORM_CHECKS ",checks," FAIL ",failures)
	w.free();quit(1 if failures else 0)
