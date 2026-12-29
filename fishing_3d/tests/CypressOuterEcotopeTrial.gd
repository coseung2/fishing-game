extends SceneTree
## CPU build of the actual scanned map, with a fresh layout calculation against
## the legacy poses in both placement passes. The live scene uses the packed text shortlist. Not an RTX test.
const Map := preload("res://maps/CypressBayou.gd")
const Outer := preload("res://maps/photoreal/CypressOuterEcotopes.gd")
const Ground := preload("res://maps/photoreal/CypressGround.gd")
const Eco := preload("res://maps/photoreal/Ecotope.gd")
var checked:=0
var failed:=0

func yes(ok:bool, label:String) -> void:
	checked+=1
	if not ok:
		failed+=1
		printerr("CYPRESS_OUTER_FAIL ",label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var w=Map.new()
	w.place_id="cypress_bayou"
	w.scanned=true
	w.enable_private_construction_rng()
	w.set_meta(&"cypress_outer_audit", {})
	w.make()
	yes(w.has_node("CypressShoreDressing") and w.has_node("Boles_bank"),"scanned map built")
	yes(not w.has_meta(&"_cypress_outer_feet"),"one-shot audit stem index released")
	yes(w.walk_radius==71. and w._trunks.size()==110,"original walking bounds and flooded trees")
	yes(w.bake!=null and w.bake.parts.has("ground_0"),"original bake reused")
	var audit:Dictionary=w.get_meta(&"cypress_outer_audit")
	for h:String in Outer.LIMIT:
		yes(audit.has(h),"reached real placement pass "+h)
		if not audit.has(h): continue
		var a:Dictionary=audit[h]
		yes(a.prefix,"untouched legacy transform prefix: "+h)
		yes(a.rng_clean,"map construction RNG unchanged: "+h)
		yes(a.planned.size()==a.laid.size() and a.laid.size()>0 and a.laid.size()<=Outer.LIMIT[h],"regenerated vs published count: "+h)
		for i in mini(a.planned.size(),a.laid.size()):
			var r:Array=a.planned[i]
			var tr:Transform3D=a.laid[i]
			var source:Transform3D=r[1]
			var p:=Vector2(tr.origin.x,tr.origin.z)
			yes(source.is_equal_approx(tr),"packed transform equals seed output: "+h)
			yes(p.length()>=Outer.MIN_R-.001 and p.length()<=Outer.MAX_R+.001,"scenery ring only")
			yes(float(r[2].gap_m)>=float(Outer.GAPS[h]),"space to legacy and new cover: "+h)
			yes(not Ground._channel(p,.8),"cast and pier corridor clear")
			yes(Eco.density(Outer.RULES[h],r[2])>0.,"valid habitat")
			if h=="water_wood":
				yes(r[2].tree_m<7.2 and tr.origin.y>0.,"floating lilies by original flooded cypress")
			else: yes(absf(tr.origin.y-float(w.drawn_height(p.x,p.y))+.024)<.0005,"grounded")
		print("CYPRESS_OUTER ",h," old=",a.old," added=",a.laid.size()," first=",a.laid[0].origin if not a.laid.is_empty() else Vector3.ZERO)
	if "--cpu-profile" in OS.get_cmdline_user_args():
		w.remove_meta(&"cypress_outer_audit")
		var samples:=[]
		for _rep in 201:
			var water:={"lily":[],"sedge":[]}
			var land:={"fern":[],"herb":[]}
			var t:=Time.get_ticks_usec()
			Outer.dress(w,water,{},true)
			Outer.dress(w,land,{},false)
			samples.append(Time.get_ticks_usec()-t)
		samples.sort()
		print("CYPRESS_OUTER_CPU two ordinary replay passes: median=",samples[100],"us p95=",samples[190],"us n=201; excludes mesh uploads/GPU/frame")
	print("CYPRESS_OUTER_TRIAL: %d checks, %d failures"%[checked,failed])
	w.free()
	quit(int(failed>0))
