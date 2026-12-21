extends RefCounted
# Stable index, name, biome, basin cross-section, water tint, eligible catch IDs.
const MAPS=[
 ['산빛 저수지',0,1.0,'234a48',[0,1,2,3,4]],
 ['솔바위 계곡',0,.39,'325e62',[0,4]],
 ['갈대 습지',0,.78,'515c36',[0,1,2]],
 ['동백 방파제',0,1.55,'244659',[3,4]],
 ['달빛 낚시터',0,.96,'13273e',[1,2,3]],
 ['정글 강',1,.52,'284839',[5,6,7]],
 ['맹그로브 수로',1,.43,'354b35',[6,7,8]],
 ['산호 석호',1,1.3,'188982',[8,9]],
 ['열대 방파제',1,1.6,'175b75',[8,9]],
 ['얼음 호수',2,1.1,'447383',[10,11]],
 ['빙하 해안',2,1.42,'265474',[12,13,14]],
 ['설원 강',2,.47,'426677',[10,11]],
 ['북항',2,1.25,'263e53',[12,13]],
 ['한류 심해',2,1.83,'122744',[12,14]]]

static func extras(w):
	var id=w.site
	var biome=MAPS[id][1]
	if id in [3,8,12]:
		for side in [-1,1]:
			for j in 8:
				w.box(Vector3(side*(9+j*1.7),.25,16+j*1.9),Vector3(3,1.15,3),'626968',true)
	if biome==2:
		var ice=CylinderMesh.new()
		ice.radial_segments=7
		ice.rings=1
		ice.height=1.
		ice.top_radius=.29
		ice.bottom_radius=.64
		var floes=[]
		for j in 54:
			var a=j*2.4+.23*sin(j*17.4)
			var x=cos(a)*(17+j%10)
			var z=sin(a)*28
			if w.shore(x,z)>-2 or (absf(x)<8 and z>0): continue
			var h=3.+j%7 if id==10 and z<0 else .12+j%4*.07
			floes.append(Transform3D(Basis(Vector3.UP,a).rotated(Vector3.RIGHT,.27*sin(j*4.)).scaled_local(Vector3(1.4+j%3,h,2.3)),Vector3(x,0,z)))
		w.batch(ice,floes,w.material('93b6cc'))
	elif biome==1:
		var trunk=CylinderMesh.new()
		trunk.top_radius=.1
		trunk.bottom_radius=.22
		trunk.height=6
		trunk.radial_segments=6
		var leaf=SphereMesh.new()
		leaf.radial_segments=8
		leaf.rings=4
		var stems=[]
		var fronds=[]
		for j in 90:
			var a=j*2.4+.23*sin(j*17.4)
			var x=sin(a)*MAPS[id][2]*39
			var z=cos(a)*39
			if absf(x)<12 and z>0 or absf(w.shore(x,z)-5)<2: continue
			var p=Vector3(x,w.height(x,z),z)
			var height=4.2+2.1*(1.+sin(j*1.73))
			stems.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1,height/6.,1)),p+Vector3.UP*height*.5))
			w.solid(p+Vector3.UP*3,Vector3(.36,6,.36))
			for k in 7:
				var b=Basis(Vector3.UP,k*TAU/7+a)*Basis(Vector3.RIGHT,-.3+.35*sin(k+a))
				fronds.append(Transform3D(b.scaled_local(Vector3(.88,.12,3.7)),p+Vector3.UP*height+b.z*1.44))
		w.batch(trunk,stems,w.material('896343'))
		w.batch(leaf,fronds,w.material('365933'))
