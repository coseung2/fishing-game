extends RefCounted
## Map-local lighthouse paint: preserve pigment, profile breaks and weather.
static func material(at:Vector3,tint:Color)->ShaderMaterial:
	var m:=ShaderMaterial.new();m.shader=preload('res://maps/photoreal/harbour/HarbourLightPaint.gdshader')
	m.set_shader_parameter('anchor',at);m.set_shader_parameter('pigment',tint)
	var scan:=preload('res://maps/Fidelity.gd').scan('concrete_wall_007')
	if not scan.is_empty():
		m.set_shader_parameter('detail_albedo',scan.albedo);m.set_shader_parameter('detail_normal',scan.normal);m.set_shader_parameter('detail_arm',scan.arm);m.set_shader_parameter('scan_mix',.45)
	return m
