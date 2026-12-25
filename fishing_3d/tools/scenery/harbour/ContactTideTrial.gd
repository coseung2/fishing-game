extends SceneTree
const DIR := "res://maps/photoreal/harbour/"
const FILES := ["HarbourCastConcrete.gdshader", "HarbourTetra.gdshader", "HarbourQuayFloor.gdshader"]
var checks:=0
var failures:=0
func check(ok:bool, msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<12:printerr(msg)
# Exact analytic reference for the shader's bounded width and biology.
func width(p:Vector3)->float:
	return .50+.20*(.54*sin(p.x*.71+p.z*.43)+.32*sin(p.x*1.61-p.z*1.23+1.4)+.14*sin(p.x*4.8+p.z*3.7-2.2))
func wet(p:Vector3)->float:
	return 1.-smoothstep(width(p)-.12,width(p),p.y)
func algae(p:Vector3)->float:
	var top:=.11+.06*sin(p.x*2.3-p.z*1.91)
	return (1.-smoothstep(top-.09,top,p.y))*smoothstep(-2.0,-.65,p.y)
func shells(p:Vector3)->float:
	var top:=.15+.02*sin(p.x*1.53+p.z*2.81)
	return (1.-smoothstep(top-.07,top,p.y))*smoothstep(-.72,-.25,p.y)
func _initialize()->void:
	var helper:=FileAccess.get_file_as_string(DIR+"HarbourContactTide.gdshaderinc")
	for fn:String in FILES:
		var path:=DIR+fn
		var shader=ResourceLoader.load(path)
		check(shader is Shader,"shader ResourceLoader failure "+fn)
		if shader is Shader:
			var material:=ShaderMaterial.new();material.shader=shader
			check(material.shader==shader,"shader assignment "+fn)
		var text:=FileAccess.get_file_as_string(path)
		check(text.contains('#include "res://maps/photoreal/harbour/HarbourContactTide.gdshaderinc"'),"shared world rule missing "+fn)
		check(text.contains("harbour_wet(wp)") and text.contains("harbour_wet_width(wp)") and text.contains("harbour_algae_band(wp)") and text.contains("harbour_shell_band(wp)"),"unused tide helper "+fn)
		check(text.contains("detail_albedo") and text.contains("detail_normal") and text.contains("detail_arm"),"scan channels lost "+fn)
	check(helper.contains(".50+.20*(.54*a+.32*b+.14*c)") and helper.contains("smoothstep(top-.12,top,p.y)"),"reference width mismatch")
	var low:=INF;var high:=-INF;var wet_count:=0;var xz_count:=0
	for x in range(-160,161,2):
		for z in range(-160,161,2):
			var p:=Vector3(x,0,z)
			var w:=width(p);xz_count+=1;low=minf(low,w);high=maxf(high,w)
			check(w>=.3 and w<=.7,"width not bounded")
			check(wet(p)==1.0 and wet(p+Vector3.UP*.71)==0.0,"surface or dry top incorrect")
			check(wet(p+Vector3.UP*(w-.12))>=.999 and wet(p+Vector3.UP*w)<=.001,"wet edge not at promised world height")
			var prev:=1.0
			for yi in range(-10,15):
				p.y=yi*.05
				var value:=wet(p)
				check(value<=prev+.00001 and value>=0. and value<=1.,"wet mask nonmonotonic")
				check(algae(p)<=.00001 and shells(p)<=.00001 if p.y>=.18 else algae(p)>=0. and shells(p)>=0.,"biology outside its band")
				prev=value;wet_count+=int(value>.5)
	print("CONTACT_TIDE renderer=",RenderingServer.get_current_rendering_method()," xz=",xz_count," width=",low,"..",high," wet_samples=",wet_count," checks=",checks," failures=",failures," (ResourceLoader + analytic CPU; GPU shader compilation not performed)")
	quit(1 if failures else 0)
