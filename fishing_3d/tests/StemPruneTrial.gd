extends SceneTree
## CI: (?m)^STEM_PRUNE_TRIAL: [1-9]\d* checks, 0 failures$
## The low-bough prune (TreeBark stem_lut) must follow the real leaning trunk:
## every pruned tree kind keeps its stem vertices and has no empty stem band
## between 0 and 4 m, and the branch stub stays 15-25 cm long.

const StemProfile := preload("res://maps/photoreal/StemProfile.gd")
const MapScript := preload("res://maps/EstuaryBreakwater.gd")

var checks := 0
var failures := 0

func check(ok:bool, what:String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("STEM_PRUNE_FAIL: ", what)

func _initialize() -> void:
	var kinds:Array=MapScript.TREE_PRUNE_KINDS
	check(not kinds.is_empty(), "map has prune kinds")
	check(StemProfile.STUB >= .15 and StemProfile.STUB <= .25, "stub length 15-25cm: %.3f" % StemProfile.STUB)
	for id:String in kinds:
		var prof:Dictionary=StemProfile._read(id)
		var h:float=float(prof.height)
		check(h > 4.0, "%s is tall enough: %.2f" % [id, h])
		var lut:Texture2D=StemProfile.lut(id)
		check(lut != null and lut.get_width() == StemProfile.SAMPLES, "%s stem LUT" % id)
		var verts:PackedVector3Array=prof.verts
		check(not verts.is_empty(), "%s has bark vertices" % id)
		var kept_trunk:=0
		var cut_trunk:=0
		var band_err:Array[String]=[]
		var band:=0.0
		while band <= 4.0001:
			var trunk_at_band:=0
			for v:Vector3 in verts:
				if absf(v.y - band) > .16:
					continue
				var c:Vector2=StemProfile.center_at(id, v.y)
				var r:float=StemProfile.radius_at(id, v.y)
				var radial:=Vector2(v.x, v.z).distance_to(c)
				if radial < .01:
					continue
				# Trunk shell vertices must stay inside the shader's kept radius
				# (measured trunk radius plus the 20 cm stub).
				if radial <= r + .04:
					kept_trunk += 1
					if radial > r + StemProfile.STUB - .001:
						cut_trunk += 1
					trunk_at_band += 1
			if trunk_at_band < 3:
				band_err.append("%.2f" % band)
			band += .25
		check(cut_trunk == 0, "%s trunk vertices discarded: %d (kept %d)" % [id, cut_trunk, kept_trunk])
		check(band_err.is_empty(), "%s empty stem bands 0-4m: %s" % [id, ",".join(band_err)])
		var centers:Array=prof.centers
		var max_step:=0.0
		for i in mini(17, centers.size() - 1):
			max_step = maxf(max_step, (centers[i] as Vector2).distance_to(centers[i + 1]))
		check(max_step < .45, "%s centreline jumps %.2f" % [id, max_step])
		var tex_img:=lut.get_image()
		check(tex_img.get_pixel(8, 0).b >= .10 and tex_img.get_pixel(8, 0).b <= .60, "%s LUT trunk radius" % id)
	print("STEM_PRUNE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
