extends RefCounted
## Photoreal tier only: mist, spray and smoke as FogVolumes lit by the
## scene's volumetric fog, in place of the web tier's flat Mist.gdshader
## sheets and Shaft.gdshader light cards. Loaded at run time from
## maps/photoreal, which the web presets do not export.
const SHADER := 'res://maps/photoreal/MistVolume.gdshader'

## One volume of drifting mist. size is the box (or ellipsoid) in metres;
## params override MistVolume.gdshader uniforms (density, scale, drift,
## tint, pool, edge).
static func add(parent: Node3D, center: Vector3, size: Vector3, params := {}, ellipsoid := false) -> FogVolume:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER)
	for k in params:
		mat.set_shader_parameter(k, params[k])
	var v := FogVolume.new()
	v.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID if ellipsoid else RenderingServer.FOG_VOLUME_SHAPE_BOX
	v.size = size
	v.material = mat
	# In the place's own space, as draw_mesh places things: maps build
	# before they enter the tree.
	v.position = center
	parent.add_child(v)
	return v
