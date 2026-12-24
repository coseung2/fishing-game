extends SceneTree
const Rock=preload("res://maps/photoreal/harbour/HarbourBeachStrata.gd")
func _initialize()->void:
	var material:ShaderMaterial=Rock._granite_material()
	var albedo:Texture2D=material.get_shader_parameter("scan_albedo")
	var normal:Texture2D=material.get_shader_parameter("scan_normal")
	var arm:Texture2D=material.get_shader_parameter("scan_arm")
	var fail:=0
	for t:Texture2D in [albedo,normal,arm]:
		if t==null or t.get_width()<128:fail+=1
		else: print("SCAN ",t.resource_path," ",t.get_width(),"x",t.get_height())
	if fail>0:quit(1);return
	var im:=albedo.get_image()
	if im.is_compressed() and im.decompress()!=OK:quit(2);return
	var lum_min:=INF;var lum_max:=-INF;var dry_min:=INF;var dry_max:=-INF;var wet_max:=0.
	var total:=0;var samples:=0
	const L:=Vector3(.2126,.7152,.0722)
	for y in range(0,im.get_height(),16):
		for x in range(0,im.get_width(),16):
			var c:Color=im.get_pixel(x,y).srgb_to_linear()
			var scan:=Vector3(c.r,c.g,c.b)
			var lum:=maxf(.0001,scan.dot(L))
			lum_min=minf(lum_min,lum);lum_max=maxf(lum_max,lum)
			for broad:float in [0.,.5,1.]:
				var reflectance:=.10+.06*clampf(.72*smoothstep(.025,.38,lum)+.28*broad,0.,1.)
				var tint:=Vector3.ONE.lerp((scan/lum).clamp(Vector3.ONE*.65,Vector3.ONE*1.35),.34)
				tint/=maxf(.001,tint.dot(L))
				var dry:=tint*reflectance
				var got:float=dry.dot(L)
				dry_min=minf(dry_min,got);dry_max=maxf(dry_max,got)
				if got<.099999 or got>.160001:fail+=1
				# Fully wet base and bounded barnacle mix, without albedo bright stripe.
				for algae:float in [0.,1.]:
					var w:= (dry*.25).lerp(Vector3(.017,.023,.014),algae*.65)
					var wet:=w.lerp(Vector3(.15,.14,.12),.35)
					wet_max=maxf(wet_max,wet.dot(L))
					if w.dot(L)>.040001:fail+=1
					total+=1
				samples+=1
	print("BEACH_GRANITE scan_lum=[",lum_min,",",lum_max,"] dry_lum=[",dry_min,",",dry_max,"] wet_with_shell_max=",wet_max," samples=",samples," checks=",samples+total," fail=",fail)
	quit(1 if fail else 0)
