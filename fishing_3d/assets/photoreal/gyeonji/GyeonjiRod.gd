extends Node3D
## Optional standalone binding. Positive angle bends toward local (dir.x,0,dir.y).
## line_exit is a child of spool. tip moves in CPU space with the shader, even at LOD changes.
const REST_TIP := Vector3(0.0,0.615,0.00266)
const FLEX_BASE := 0.259
const FLEX_SPAN := 0.351
func set_bend(angle:float, dir_xz:Vector2=Vector2.RIGHT) -> void:
 var a:float=clampf(angle,-1.15,1.15)
 var d:=Vector2.RIGHT if dir_xz.length()<.0001 else dir_xz.normalized()
 for n in [$BodyL0,$BodyL1]:
  n.set_instance_shader_parameter("bend_radians",a)
  n.set_instance_shader_parameter("bend_dir",d)
 if absf(a)<=.001:
  $tip.transform=Transform3D(Basis.IDENTITY,REST_TIP)
  return
 var axis:=Vector3(d.y,0,-d.x)
 var b:=Basis(axis,a)
 var dx:float=FLEX_SPAN/a*2.0*pow(sin(.5*a),2.0)
 var centre:=Vector3(d.x*dx,FLEX_BASE+FLEX_SPAN/a*sin(a),d.y*dx)
 $tip.transform=Transform3D(b,centre+b*(REST_TIP-Vector3.UP*(FLEX_BASE+FLEX_SPAN)))
func set_spool_angle(radians:float) -> void:
 $spool.rotation.y=radians

