extends RefCounted
## Render tier, chosen by the renderer the game started with. The game is
## built for Forward+ (the project default and the "Windows Photoreal" export
## preset): screen-space occlusion, bounce light and reflections, volumetric
## fog, soft shadows and 2K scanned surfaces from assets/photoreal. Headless
## runs (the trials) have no Forward+ renderer and build the plain look.
## Game logic and scenes are shared; only looks branch on this.

const DIR:='res://assets/photoreal/'
const WET_STONE:='res://maps/photoreal/WetStone.gdshader'
## The rock scan RockKit.stone_material lays over basalt and granite when a
## map does not name one; set from the place's look as each map enters.
static var rock_scan:=''

static func photoreal()->bool:
	# Headless still reports forward_plus, but it draws nothing: keep the
	# trials on the plain look they check.
	return RenderingServer.get_current_rendering_method()=='forward_plus' and DisplayServer.get_name()!='headless'

## A Poly Haven scan as {albedo, normal, arm}; arm packs ambient occlusion
## (R), roughness (G) and metal (B). Empty off the photoreal tier or when
## the files are missing, so callers keep their plain textures.
static func scan(id:String)->Dictionary:
	if not photoreal(): return {}
	var p:=DIR+id
	if not ResourceLoader.exists(p+'_diff.webp'): return {}
	return {'albedo':load(p+'_diff.webp'),'normal':load(p+'_nor.webp'),'arm':load(p+'_arm.webp')}

## How strongly a scan's normal map relieves the stone, on both materials
## below, so the dry and the wet stone match.
const SCAN_RELIEF:=1.2

## A world-space triplanar material from a scan, for rocks and slabs.
static func scan_material(id:String,scale:=.35,tint:=Color.WHITE)->StandardMaterial3D:
	var s:=scan(id)
	if s.is_empty(): return null
	var m:=StandardMaterial3D.new()
	m.albedo_texture=s.albedo
	m.albedo_color=tint
	m.normal_enabled=true
	m.normal_texture=s.normal
	m.normal_scale=SCAN_RELIEF
	m.roughness_texture=s.arm
	m.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.ao_enabled=true
	m.ao_texture=s.arm
	m.ao_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_triplanar=true
	m.uv1_world_triplanar=true
	m.uv1_triplanar_sharpness=4.0
	m.uv1_scale=Vector3.ONE*scale
	return m

## The scan as scan_material lays it, wet near the water (WetStone.gdshader):
## soaked, darker and glossy below wet_height metres above water_y, with
## drips, pooled hollows and an algae film. porosity sets how dark soaked
## stone gets (0 to 1) and algae how much film grows on it. Null off the photoreal tier or
## when the files are missing.
static func wet_scan_material(id:String,scale:=.35,tint:=Color.WHITE,water_y:=0.0,wet_height:=.32,porosity:=.7,algae:=.35)->ShaderMaterial:
	var s:=scan(id)
	if s.is_empty() or not ResourceLoader.exists(WET_STONE): return null
	var m:=ShaderMaterial.new()
	m.shader=load(WET_STONE)
	m.set_shader_parameter('albedo_scan',s.albedo)
	m.set_shader_parameter('normal_scan',s.normal)
	m.set_shader_parameter('arm_scan',s.arm)
	m.set_shader_parameter('scale',scale)
	m.set_shader_parameter('tint',tint)
	m.set_shader_parameter('water_y',water_y)
	m.set_shader_parameter('wet_height',wet_height)
	m.set_shader_parameter('porosity',porosity)
	m.set_shader_parameter('algae',algae)
	m.set_shader_parameter('normal_depth',SCAN_RELIEF)
	return m
