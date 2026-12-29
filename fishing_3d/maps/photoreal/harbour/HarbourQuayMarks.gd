extends RefCounted
## Sparse actual working-apron marks in world metres. No RNG, no extra
## geometry. A tiny lossless sidecar stores the default apron only.
const Baked:=preload('res://maps/Baked.gd')
const BAKE_ID:='estuary_quay_marks'
const BAKE_SHA:='3f52607676b98c848b0e8b5e6d0434e684ee8979f062520add05c3df96d637c9'
# 2048x512 RGB8 and all mip levels down to 1x1 (both dimensions clamp at 1).
const BAKE_DATA_BYTES:=4194309
const BAKE_ANCHOR:=Vector2(20.34,38.15)
const SHADER=preload('res://maps/photoreal/harbour/HarbourQuayFloor.gdshader')
const ORIGIN:=Vector2(-2.,34.)
const SIZE:=Vector2(44.,8.)
const PIXELS:=Vector2i(2048,512)
const CELL:=Vector2(44./2048.,8./512.)

static func _ellipse(q:Vector2,center:Vector2,half:Vector2)->float:
	return 1.-smoothstep(.70,1.03,((q-center)/half).length())

static func _stamp(img:Image,center:Vector2,direction:Vector2,half:Vector2,mode:int,strength:float,seed_value:int)->void:
	var way:=direction.normalized()
	if way.length_squared()<.01:way=Vector2.RIGHT
	var side:=way.orthogonal()
	var radius:=maxf(half.x,half.y)*1.40
	var a:=Vector2i(((center-Vector2.ONE*radius-ORIGIN)/CELL).floor())
	var b:=Vector2i(((center+Vector2.ONE*radius-ORIGIN)/CELL).ceil())
	for iy in range(maxi(0,a.y),mini(PIXELS.y,b.y+1)):
		for ix in range(maxi(0,a.x),mini(PIXELS.x,b.x+1)):
			var p:=ORIGIN+(Vector2(ix,iy)+Vector2.ONE*.5)*CELL-center
			var q:=Vector2(p.dot(side),p.dot(way))
			var s:float=0.
			if mode==0 or mode==3:
				var heel:=_ellipse(q,Vector2(0.,-.083),Vector2(.050,.057))
				var ball:=_ellipse(q,Vector2(.007,.063),Vector2(.064,.092))
				var arch:=_ellipse(q,Vector2(.017,-.006),Vector2(.038,.060))*.46
				var tread:=.58+.42*smoothstep(-.28,.55,sin((q.y+absf(q.x)*.46)*TAU/.034+float(seed_value)*.7))
				var wear:=.82+.18*sin(q.x*42.+q.y*21.+seed_value)
				s=maxf(heel,maxf(ball,arch))*tread*wear
			else:
				var qq:=q/half
				var theta:=atan2(qq.y,qq.x)
				var l:=qq.length()+.095*sin(theta*5.+seed_value)+.060*cos(theta*9.-seed_value*.4)
				var core:=1.-smoothstep(.24,.96,l)
				var density:=.76+.18*sin(q.x*18.+q.y*7.+seed_value*.9)+.06*sin(q.x*49.-q.y*29.)
				s=core*density
			if s<.006:continue
			var old:=img.get_pixel(ix,iy)
			var alpha:=clampf(s*strength,0.,1.)
			if mode==2:old.g=maxf(old.g,alpha)
			elif mode==3:old.b=maxf(old.b,alpha)
			else:old.r=maxf(old.r,alpha)
			img.set_pixel(ix,iy,old)

static func _track(img:Image,a:Vector2,b:Vector2,seed_value:int,wet:float,records:Array)->void:
	var travel:=b-a
	var way:=travel.normalized()
	var side:=way.orthogonal()
	var n:=maxi(3,roundi(travel.length()/.51))
	for i in n:
		if posmod(i*7+seed_value,11) in [2,8]:continue
		var f:=float(i)/float(n-1)
		var sign_x:float=-1. if i%2 else 1.
		var p:=a.lerp(b,f)+side*(sign_x*.105+.17*sin(f*PI+seed_value*.33)+.04*sin(i*2.1+seed_value))
		var heading:=way.rotated(sign_x*.11+.05*cos(i*4.+seed_value))
		var mode:=3 if f>.72 and posmod(i+seed_value,3)==0 else 0
		var strength:=wet*lerpf(1.,.36,f)*(.82+.18*cos(i*4.6+seed_value))
		_stamp(img,p,heading,Vector2(.085,.18),mode,strength,seed_value+i)
		records.append([p,mode])

static func raster(oil_anchor:Vector2=Vector2(20.34,38.15))->Dictionary:
	var img:=Image.create_empty(PIXELS.x,PIXELS.y,false,Image.FORMAT_RGB8)
	img.fill(Color(0.,0.,0.,1.))
	var records:Array=[]
	_track(img,Vector2(16.25,35.45),Vector2(19.25,38.05),611,.66,records)
	_track(img,Vector2(20.0,35.48),Vector2(22.15,37.78),731,.71,records)
	_track(img,Vector2(23.05,36.15),Vector2(18.55,37.45),827,.46,records)
	for row:Array in [[Vector2(16.75,35.65),Vector2(.19,.38),.33],[Vector2(20.3,35.29),Vector2(.24,.50),.48],[Vector2(23.85,36.56),Vector2(.45,.62),.42],[Vector2(13.1,35.22),Vector2(.26,.35),.37]]:
		_stamp(img,row[0],Vector2.RIGHT,row[1],1,row[2],roundi(row[0].x*91.))
		records.append([row[0],1])
	# Splash/meltwater confined to the near working apron, not arbitrary oil.
	for row:Array in [[Vector2(16.04,34.65),Vector2(.27,.56),.52],[Vector2(16.46,35.08),Vector2(.18,.33),.38],[Vector2(17.06,38.45),Vector2(.22,.36),.46],[Vector2(17.37,37.99),Vector2(.12,.24),.28]]:
		_stamp(img,row[0],Vector2(.65,.76),row[1],1,row[2],roundi(row[0].x*89.+row[0].y*11.))
		records.append([row[0],1])
	# Washdown from every working sorting station, flowing toward the quay edge.
	# Existing station world positions, not a camera crop.
	for i in 4:
		var station:=Vector2([7.0,12.4,24.6,32.8][i],36.6+.5*(i%2))
		for j in 8:
			var f:=float(j)/7.
			var p:=station+Vector2(.32*sin(j*1.7+i),-f*1.8)
			_stamp(img,p,Vector2(.12,-1.),Vector2(.38+.28*(1.-f),.55),1,.62-.24*f,912+i*47+j)
			records.append([p,1])
	# Grease can/axle service beside the actual parked cart, not arbitrary
	# oil around the crates. Small oily drips and two worked-in patches.
	for row:Array in [[Vector2(-.12,.06),Vector2(.13,.24),.65],[Vector2(.08,-.10),Vector2(.10,.16),.49],[Vector2(.28,.16),Vector2(.045,.09),.36],[Vector2(-.40,.17),Vector2(.035,.06),.27],[Vector2(-.26,-.18),Vector2(.035,.080),.33],[Vector2(.18,-.22),Vector2(.025,.045),.28]]:
		var p:Vector2=oil_anchor+row[0]
		_stamp(img,p,Vector2(.83,.55),row[1],2,row[2],roundi(p.x*71.+p.y*17.))
		records.append([p,2])
	return {'image':img,'records':records,'oil_anchor':oil_anchor}

## Pixel bytes include every mip generated by the original Image, not a GPU
## readback or an imported VRAM texture. No renderer resource survives a visit.
static func _cached(oil_anchor:Vector2)->Dictionary:
	if oil_anchor!=BAKE_ANCHOR:return {}
	var path:=Baked.path_of(BAKE_ID)
	# Verify the small sidecar before trusting its uncompressed-size header.
	if not FileAccess.file_exists(path) or FileAccess.get_sha256(path)!=BAKE_SHA:return {}
	var d:=Baked.read(BAKE_ID)
	if d.get('anchor')!=BAKE_ANCHOR or d.get('size')!=PIXELS or d.get('format')!=Image.FORMAT_RGB8 or d.get('mips')!=true:return {}
	var bytes:PackedByteArray=d.get('bytes',PackedByteArray())
	if bytes.size()!=BAKE_DATA_BYTES:return {}
	return {'image':Image.create_from_data(PIXELS.x,PIXELS.y,true,Image.FORMAT_RGB8,bytes),'records':d.records,'oil_anchor':oil_anchor}

static func _ready_image(oil_anchor:Vector2)->Dictionary:
	var cached:=_cached(oil_anchor)
	if not cached.is_empty():return cached
	var r:=raster(oil_anchor)
	r.image.generate_mipmaps()
	return r

static func material(oil_anchor:Vector2=BAKE_ANCHOR)->ShaderMaterial:
	var r:=_ready_image(oil_anchor)
	var img:Image=r.image
	var m:=ShaderMaterial.new();m.shader=SHADER
	# Exact original Harbour.sea_concrete(Color('6d6a63'),.36) uniforms.
	# Do not read back through the renderer (dummy has no parameter values).
	var params:={'base_color':Color('6d6a63'),'wet_line':.42,'vesicles':.35,'lichen':.12,'detail_scale':.36,'mirror_level':0.,'barnacles':0.,'stain':1.,'drums':0.}
	var scan:=preload('res://maps/Fidelity.gd').scan('concrete_wall_007')
	if not scan.is_empty():params.merge({'detail_albedo':scan.albedo,'detail_normal':scan.normal,'detail_arm':scan.arm,'detail_mix':.85})
	for k in params:m.set_shader_parameter(k,params[k])
	m.set_shader_parameter('quay_marks',ImageTexture.create_from_image(img))
	m.set_meta('mark_records',r.records)
	m.set_meta('oil_anchor',oil_anchor)
	return m
