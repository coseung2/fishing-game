extends Node3D

var mat: ShaderMaterial
var pulse := Vector4(0,0,5,0)
var previous := Vector4(0,0,5,0)
var velocity := Vector2.ZERO
var drops := MultiMeshInstance3D.new()
var detailed := true

func setup(water_material):
	mat=water_material
	var bead=SphereMesh.new()
	bead.radius=.018
	bead.height=.052
	bead.radial_segments=6
	bead.rings=3
	var foam=StandardMaterial3D.new()
	foam.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	foam.albedo_color=Color('cde6e3')
	bead.material=foam
	drops.multimesh=MultiMesh.new()
	drops.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	drops.multimesh.mesh=bead
	drops.multimesh.instance_count=18
	drops.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drops.layers=2
	drops.hide()
	add_child(drops)

func impact(at:Vector3, strength:float):
	previous=pulse
	pulse=Vector4(at.x,at.z,0,strength)
	drops.position=Vector3(at.x,0,at.z)

func advance(dt:float, at:Vector3, delta_pos:Vector3, fighting:bool):
	pulse.z+=dt
	previous.z+=dt
	mat.set_shader_parameter('ring',pulse)
	mat.set_shader_parameter('older',previous)
	if fighting and detailed:
		var speed=Vector2(delta_pos.x,delta_pos.z)/maxf(dt,.0001)
		velocity=velocity.lerp(speed.limit_length(4),1-exp(-12*dt))
	else:
		velocity=Vector2.ZERO
	var flow=velocity*smoothstep(-.15,.01,at.y)
	mat.set_shader_parameter('trail',Vector4(at.x,at.z,flow.x,flow.y))
	var t=pulse.z
	drops.visible=detailed and t<.58 and pulse.w>.4
	if not drops.visible: return
	for i in drops.multimesh.instance_count:
		var angle=TAU*i/18.0
		var radius=(.055+t*(.8+.24*sin(i*5.1)))*pulse.w
		var y=t*((2.3+.48*cos(i*2.4))*pulse.w-5.3*t)
		var pos=Vector3(cos(angle)*radius,y,sin(angle)*radius)
		var size=smoothstep(0,.06,y)*pulse.w
		drops.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*maxf(.001,size)),pos))
