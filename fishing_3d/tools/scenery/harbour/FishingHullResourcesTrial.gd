extends SceneTree
const Hull=preload("res://maps/photoreal/harbour/HarbourFishingHull.gd")
func _initialize():
	var fails:=0
	var m:=Hull.hull_finish(9.2,"2f5f9e",70)
	for p:String in ["gelcoat","surface_normal","rust_scan","rust_normal","rust_arm"]:
		var t=m.get_shader_parameter(p)
		print("HULL_TEXTURE ",p," assigned=",t is Texture2D," size=",t.get_size() if t is Texture2D else Vector2.ZERO)
		if not t is Texture2D:fails+=1
	var font:Font=load("res://Gowun.ttf")
	for ch:String in ["솔","바","람","7","호"]:
		var ok:=font!=null and font.has_char(ch.unicode_at(0))
		print("REG_GLYPH ",ch," available=",ok)
		if not ok:fails+=1
	print("RESOURCE_CHECK errors=",fails," (headless Resources; no GPU compile)")
	quit(1 if fails else 0)
