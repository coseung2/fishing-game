extends SceneTree
## Contact-band maths and actual imported hull data; not a GPU pixel test.
const Kit:=preload('res://maps/photoreal/CasimbuCanoe.gd')
var checks:=0
var failures:=0
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<12:printerr(msg)
func _initialize():run.call_deferred()
func run():
	var mesh:=load(Kit.DIR+'dugout.obj') as ArrayMesh
	var a:Array=[]
	for i in mesh.get_surface_count():
		if Kit._slot(mesh,i)=='hull':a=mesh.surface_get_arrays(i)
	ck(not a.is_empty(),'actual imported hull')
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var unique:Dictionary={}
	for p in v:unique[p]=true
	ck(unique.size()==1325 and ix.size()/3==2496,'actual outer hull unique and triangle count')
	var mincross:=100000
	var maxcross:=0
	var minlength:=INF
	var maxlength:=0.
	var depths:=Vector2(INF,-INF)
	for h:float in [-.035,0.,.035]:
		for pitch:float in [-.015,0.,.015]:
			for roll:float in [-.025,0.,.04]:
				var t:=Transform3D(Basis.from_euler(Vector3(pitch,.4,roll)),Vector3(13.2,h,9.))
				var transformed:=PackedVector3Array()
				var lo:=INF
				var hi:=-INF
				for p in v:
					var q:=t*(p+Vector3(0,-.07,0))
					transformed.append(q)
					lo=minf(lo,q.y);hi=maxf(hi,q.y)
				var count:=0
				var length:=0.
				for i in range(0,ix.size(),3):
					var points:Array[Vector3]=[]
					for pair:Array in [[0,1],[1,2],[2,0]]:
						var p:=transformed[ix[i+pair[0]]]
						var q:=transformed[ix[i+pair[1]]]
						if (p.y<0. and q.y>0.) or (p.y>0. and q.y<0.):points.append(p.lerp(q,-p.y/(q.y-p.y)))
					if points.size()==2:
						count+=1
						length+=points[0].distance_to(points[1])
				ck(lo<-.16 and hi>.27 and count>=220 and count<=229 and length>10.49 and length<10.60,'actual cross-section without lowering')
				mincross=mini(mincross,count);maxcross=maxi(maxcross,count)
				minlength=minf(minlength,length);maxlength=maxf(maxlength,length)
				depths=Vector2(minf(depths.x,lo),maxf(depths.y,lo))
				if h==0. and pitch==0. and roll==0.:print('CANOE_NOMINAL boundsY=',lo,'/',hi,' crossings=',count,' line=',length)
	var m:=Kit._finish('hull',Color('b8453a'),false)
	var bank:=Kit._finish('hull',Color('2f7a5a'),true)
	ck(m.shader==Kit.FINISH and m.get_shader_parameter('part_kind')==0 and not m.get_shader_parameter('beached'),'original afloat material dispatch')
	ck(bank.get_shader_parameter('beached'),'bank bypass')
	for id:String in ['grain','grain_normal','arm']:
		var tex:=m.get_shader_parameter(id) as Texture2D
		ck(tex!=null and tex.get_width()==2048 and tex.get_height()==2048,'actual existing material texture')
	var code:=m.shader.code
	ck(code.contains('if(CAMERA_POSITION_WORLD.y<-.015 && world_at.y<-.001)discard;'),'mirror discard preserved')
	ck(code.contains('if(!beached)') and code.contains('float y=world_at.y;'),'world-space afloat only')
	var film_range:=Vector2(INF,-INF)
	for d in 21:
		for l in 21:
			for k in range(-26,27):
				var rough:=float(d)/20.;var light:=float(l)/20.;var z:=float(k)/10.
				var top:=clampf(.044+.009*(1.-2.*rough)+.007*sin(z*4.7+rough*5.),.030,.060)
				film_range=Vector2(minf(film_range.x,top),maxf(film_range.y,top))
				for y:float in [-.2,-.042,-.025,-.024,-.005,0.,.001,.006,.03,.06,.061,.1]:
					var film:=1.-smoothstep(.006,top,y)
					var meniscus:float=(1.-smoothstep(.004,.024,-y))*(1. if y<=0. else 0.)
					var bio:float=(1.-smoothstep(-.042,-.005,y))*smoothstep(.40,.72,rough*.55+(1.-light)*.45)
					var rug:=lerpf(lerpf(clampf(.50+.36*rough,.62,.94),.42+.10*rough,film),.35+.10*rough,meniscus*.42)
					var spec:=lerpf(lerpf(.085,.22,film),.26,meniscus*.40)
					ck(top>=.03 and top<=.06 and film>=0. and film<=1. and bio>=0. and bio<=1. and meniscus>=0. and meniscus<=1. and (y<.061 or film==0.) and (y<-.005 or bio==0.) and ((y<=0. and y>-.024) or meniscus==0.) and rug>=.3905 and rug<=.861 and spec>=.0849 and spec<=.2361,'bounded contact response')
	print('CANOE_CONTACT_TRIAL checks=',checks,' errors=',failures,' film_top=',film_range,' draft extrema=',depths,' crossing=',mincross,'..',maxcross,' length=',minlength,'..',maxlength)
	quit(1 if failures else 0)
