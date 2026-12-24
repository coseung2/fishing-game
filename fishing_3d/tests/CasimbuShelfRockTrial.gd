extends SceneTree
const Shelf=preload("res://maps/photoreal/CasimbuShelfRock.gd")
const CENTER:=Vector3(17.6,.3,-.4)
var failures:=0
var checks:=0
class Fixture extends Node3D:
	var bodies:Array=[]
	func solid_at(xf:Transform3D,size:Vector3):
		var b:=StaticBody3D.new()
		var c:=CollisionShape3D.new()
		var shape:=BoxShape3D.new()
		shape.size=size
		c.shape=shape
		b.add_child(c)
		b.transform=xf
		add_child(b)
		bodies.append(b)
		return b
func check(ok:bool,msg:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<=30: push_error(msg)
func key(p:Vector3)->String:
	return "%d,%d,%d"%[roundi(p.x*1e6),roundi(p.y*1e6),roundi(p.z*1e6)]
func geometry(mesh:ArrayMesh,size:Vector3)->Array:
	var arr=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
	var triangles:Array=[]
	var uses:Dictionary={}
	var volume:=0.0
	for i in range(0,v.size(),3):
		var a:=v[i]; var b:=v[i+1]; var c:=v[i+2]
		var cross:Vector3=(c-a).cross(b-a)
		check(cross.length_squared()>1e-12,"Nondegenerate")
		check(cross.dot(n[i]+n[i+1]+n[i+2])>0.0,"Outward geometric/smooth agreement")
		check(a.is_finite() and b.is_finite() and c.is_finite(),"Finite")
		volume+=a.dot(c.cross(b))/6.0
		triangles.append([a,b,c])
		for q in [[a,b],[b,c],[c,a]]:
			var x:=key(q[0]); var y:=key(q[1])
			var e:=x+"|"+y if x<y else y+"|"+x
			var uses_edge:Vector2i=uses.get(e,Vector2i.ZERO)
			uses[e]=uses_edge+Vector2i(1,1 if x<y else -1)
	for e in uses:
		check(uses[e]==Vector2i(2,0),"Closed and consistently wound edge")
	check(volume>size.x*size.y*size.z*.70,"Positive solid volume "+str(volume))
	check(mesh.get_aabb().end.y<=size.y*.5+.0001,"Never above collider")
	return triangles

func top_ray(tris:Array,xf:Transform3D,wx:float,wz:float)->float:
	var inv:=xf.affine_inverse()
	var orig:=inv*Vector3(wx,10.0,wz)
	var dir:Vector3=inv.basis*Vector3.DOWN
	var best:float=-INF
	for tri in tris:
		var hit=Geometry3D.ray_intersects_triangle(orig,dir,tri[0],tri[1],tri[2])
		if hit!=null: best=maxf(best,(xf*hit).y)
	return best

func collider_top(xf:Transform3D,size:Vector3,wx:float,wz:float)->float:
	var inv:=xf.affine_inverse()
	var orig:=inv*Vector3(wx,10,wz)
	var dir:Vector3=inv.basis*Vector3.DOWN
	var t:float=(size.y*.5-orig.y)/dir.y
	var p:=orig+dir*t
	if absf(p.x)>size.x*.5+.000001 or absf(p.z)>size.z*.5+.000001: return -INF
	return (xf*p).y

# Conservative gross visible-facing triangle area below the maximum wet
# threshold. Not a screenshot black-pixel metric; excludes downward faces.
func wet_fraction(tris:Array,xf:Transform3D)->float:
	var total:=0.0
	var wet:=0.0
	for tri in tris:
		var a:Vector3=xf*tri[0]
		var b:Vector3=xf*tri[1]
		var c:Vector3=xf*tri[2]
		var n:Vector3=(c-a).cross(b-a)
		var area:=n.length()*.5
		if n.normalized().y < -.15:continue
		total+=area
		var points:Array=[a,b,c]
		var clipped:Array=[]
		for j in 3:
			var p:Vector3=points[j]
			var q:Vector3=points[(j+1)%3]
			if p.y<=.0725:clipped.append(p)
			if (p.y<=.0725)!=(q.y<=.0725):
				clipped.append(p.lerp(q,(.0725-p.y)/(q.y-p.y)))
		for j in range(1,clipped.size()-1):
			wet+=(clipped[j]-clipped[0]).cross(clipped[j+1]-clipped[0]).length()*.5
	return wet/maxf(total,.0001)

func clusters(tris:Array,size:Vector3)->void:
	var count:=clampi(roundi(size.z/.9),3,6)
	check(tris.size()==2112+count*288,"actual cluster count, 288 triangles per rounded mass")
	for i in count:
		var low:=Vector3.INF
		var high:=-Vector3.INF
		for j in range(2112+i*288,2112+(i+1)*288):
			for p:Vector3 in tris[j]:
				low=low.min(p); high=high.max(p)
		var span:=high-low
		check(maxf(span.x,span.z)>=.5 and maxf(span.x,span.z)<=2.0,"rock dimensions 0.5~2m")
		check(low.x>=-size.x*.5 and high.x<=size.x*.5 and low.z>=-size.z*.5 and high.z<=size.z*.5,"within original horizontal collider")
		check(high.y<=size.y*.5-.03,"no rock protrudes into stance")
	print("Shelf rounded cluster components=",count)

func _initialize():
	var f:=Fixture.new()
	root.add_child(f)
	var transforms:=[Transform3D(Basis(Vector3.UP,.25),CENTER),Transform3D(Basis(Vector3.UP,-.3).rotated(Vector3.FORWARD,-.05),CENTER+Vector3(-2.2,-.12,1.6)),Transform3D(Basis(Vector3.UP,.5).rotated(Vector3.RIGHT,.06),CENTER+Vector3(1.6,.08,-2.6))]
	var sizes:=[Vector3(5.4,.6,4.4),Vector3(2.8,.5,2.4),Vector3(3.2,.6,2.6)]
	var mat:=StandardMaterial3D.new()
	var tri_by_slab:Array=[]
	var max_depth:=0.0
	var samples:=0
	var total_tri:=0
	for i in 3:
		var node:=Shelf.replace_visual(f,transforms[i],sizes[i],mat,i)
		var tris:=geometry(node.mesh,sizes[i])
		tri_by_slab.append(tris)
		clusters(tris,sizes[i])
		var wet:=wet_fraction(tris,transforms[i])
		print("Shelf gross non-downward wet area fraction ",i," = ",wet)
		check(wet<=.30,"potential wet coating <=30% of gross non-downward area")
		total_tri+=tris.size()
		check(f.bodies[i].transform==transforms[i],"Exact collider transform")
		check(f.bodies[i].get_child(0).shape.size==sizes[i],"Exact box size")
		check(node.transform==transforms[i],"Mesh transform")
		for dx in range(15):
			for dz in range(13):
				var p:Vector3=transforms[i]*Vector3(lerpf(-sizes[i].x*.5+.025,sizes[i].x*.5-.025,float(dx)/14),sizes[i].y*.5,lerpf(-sizes[i].z*.5+.025,sizes[i].z*.5-.025,float(dz)/12))
				var h:=top_ray(tris,transforms[i],p.x,p.z)
				var d:=p.y-h
				max_depth=maxf(max_depth,d)
				samples+=1
				check(is_finite(h) and d>=-.0001 and d<=.0122,"Local support depth "+str(d))
	check(f.bodies.size()==3,"Three exact colliders")
	for q in [Vector2(17.3,0),Vector2(16.6,-.7),Vector2(16.5,1.0)]:
		var tex_y:float=-INF
		var phy_y:float=-INF
		for i in 3:
			tex_y=maxf(tex_y,top_ray(tri_by_slab[i],transforms[i],q.x,q.y))
			phy_y=maxf(phy_y,collider_top(transforms[i],sizes[i],q.x,q.y))
		check(is_equal_approx(phy_y,.6),"Original stance +.6")
		check(phy_y-tex_y>=-.0001 and phy_y-tex_y<=.0122,"Stance support")
		print("Stance ",q," collision=",phy_y," visual=",tex_y," eye=",phy_y+1.62)
	print("CasimbuShelfRockTrial: ",checks," checks ",failures," failures; ",total_tri," triangles; ",samples," support samples; max depth ",max_depth,"m")
	f.queue_free()
	await process_frame
	quit(1 if failures else 0)
