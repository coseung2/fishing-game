extends RefCounted
## Fit to an existing *rendered* opaque dry mud surface. No terrain/physics edits.
## height_xz(x: float, z: float) -> float metres. An invalid site is a refusal to place.
static func fit(xz: Vector2, height_xz: Callable, yaw: float = 0.0) -> Dictionary:
 if not height_xz.is_valid():
  return {"accepted":false, "reason":"no surface sampler"}
 var samples: Array[Vector3] = []
 var total := 0.0
 for j in range(-4,5):
  for i in range(-4,5):
   var p:=Vector2(i,j)*0.0675
   if p.length() > 0.282:
    continue
   var h:=float(height_xz.call(xz.x+p.x,xz.y+p.y))
   if not is_finite(h):
    return {"accepted":false, "reason":"invalid height"}
   samples.append(Vector3(p.x,h,p.y))
   total+=h
 var mean:=total/samples.size()
 var sx:=0.0
 var sz:=0.0
 var xx:=0.0
 var zz:=0.0
 for p in samples:
  sx+=p.x*(p.y-mean)
  sz+=p.z*(p.y-mean)
  xx+=p.x*p.x
  zz+=p.z*p.z
 sx/=xx
 sz/=zz
 var hi:=-INF
 var lo:=INF
 for p in samples:
  var residual:=p.y-(mean+sx*p.x+sz*p.z)
  hi=maxf(residual,hi)
  lo=minf(residual,lo)
 var normal:=Vector3(-sx,1.0,-sz).normalized()
 # On rippled/curved terrain, do NOT float the patch just to clear one hump.
 if hi-lo > 0.003 or normal.y < cos(deg_to_rad(12.0)):
  return {"accepted":false,"reason":"non-planar or steep", "residual_span_m":hi-lo}
 var x_axis:=Vector3(cos(yaw),0.0,-sin(yaw))
 x_axis=(x_axis-normal*x_axis.dot(normal)).normalized()
 var z_axis:=x_axis.cross(normal).normalized()
 var basis:=Basis(x_axis,normal,z_axis)
 return {"accepted":true,"transform":Transform3D(basis,Vector3(xz.x,mean+maxf(hi,0.0),xz.y)), "residual_span_m":hi-lo, "samples":samples.size()}

