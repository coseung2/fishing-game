extends RefCounted
## Mist only. One connected erosion surface; the discontinuities are measured in
## metres, and die out inside their own sectors. No plate instances or tiled rows.
## Author-built geometry (fixed survey station/seed 64173). +Z points at the pool.
const SEED := 64173
const WIDTH := 40.6
const FRONT_N := 77
const RIM_N := 6
const CAP_N := 24
const ALONG_N := 163
const H_X := [-20.30,-18.20,-16.30,-14.45,-12.0,-9.35,-7.55,-5.5,-3.5,-2.45,-1.72,-1.32,-1.11,-.96,-.66,.0,.66,.97,1.14,1.31,1.64,2.12,3.22,4.6,6.28,8.45,10.56,12.52,15.4,17.35,19.12,20.30]
const H_Y := [4.80,6.15,7.43,8.34,8.10,9.48,9.24,8.08,8.43,7.70,7.13,6.58,6.39,6.265,6.22,6.19,6.205,6.235,6.40,6.51,6.59,6.60,6.81,6.57,6.98,7.62,8.36,8.28,8.91,7.61,6.37,5.38]
const R_X := [-20.3,-17.5,-14.0,-12.72,-10.1,-7.0,-5.0,-3.2,-2.0,-1.2,0.0,1.0,1.8,3.25,5.15,7.32,9.8,12.3,15.2,17.9,20.3]
const R_Z := [3.2,3.05,2.75,2.02,2.56,3.30,2.95,2.48,2.84,3.16,3.23,3.13,2.16,.91,.27,.37,.95,1.80,2.42,2.16,2.53]
# No second light grey boulder pile across the channel. Positions relative to
# the notch, z increase towards the pool; full main axis dimensions in metres.
const FEET := [
	[-5.15,4.20,2.26,1.57,1.38, .80],[-4.08,5.36,1.32,1.17,.93,2.64],
	[-3.35,4.46,.87,.73,.63,-.61],[2.73,4.12,1.69,1.18,1.00,1.37],
	[4.95,3.92,2.38,1.59,1.41,2.74],[6.43,4.68,1.07,.88,.75,-1.0],
	[9.17,4.76,1.84,1.35,1.12,-.48]]
static func _curve(x:float,xs:Array,ys:Array)->float:
	var k:=clampi(xs.bsearch(x)-1,0,xs.size()-2)
	var u:=clampf((x-float(xs[k]))/(float(xs[k+1])-float(xs[k])),0.,1.)
	# Demi-smoothed piecewise chords preserve long unequal planes rather than balls.
	return lerpf(float(ys[k]),float(ys[k+1]),lerpf(u,u*u*(3.-2.*u),.52))
static func _bell(v:float)->float: return exp(-v*v)
static func _span(v:float,mid:float,half:float,feather:float)->float:
	return 1.-smoothstep(maxf(.0,half-feather),half,absf(v-mid))
static func _wave(x:float,y:float)->float:
	return .44*sin(.94*x+.38*y+1.5*sin(.32*x-.17*y))+.31*sin(.46*x-.91*y+.8)+.25*sin(1.51*x+.74*y+1.2)
static func _hash(i:int,j:int)->float:
	var v:=sin(float(i)*127.13+float(j)*311.72+float(SEED)*.137)*43758.5453
	return 2.*(v-floorf(v))-1.
static func _planar_grain(a:float,b:float)->float:
	# Linear, not rounded, interpolation inside staggered triangular facets.
	# Used selectively on fracture returns; the lower polished swales stay quiet.
	var i:=floori(a);var j:=floori(b);var x:=a-i;var y:=b-j
	var h:=_hash(i,j);var d:=_hash(i+1,j+1)
	if x>y:
		var t:=_hash(i+1,j);return h+x*(t-h)+y*(d-t)
	var t:=_hash(i,j+1);return h+y*(t-h)+x*(d-t)
# x/y coordinates are metres, relative to the central fall and pool surface.
# Each row gives joint centre x, y, signed dip/lean, along-span half-length,
# physical aperture (m), recess, and opposing plate displacement (m).
# Horizontal traces carry a sparse kink (2–4m between strike changes); their
# aperture is 1–4cm outside short spalled pockets. The last fields are kink
# position and signed tangent change. The cross joints end against these traces.
const SHEET := [
	[-13.35,3.77,.285,4.7,.025,.055,.22,-.75,.144],[-6.52,6.20,-.245,3.7,.032,.051,.14,.32,-.18],
	[7.50,3.88,-.295,4.10,.021,.070,.31,-.50,-.132],[14.83,5.60,.335,3.65,.029,.062,.19,.16,.16]]
# x/y at centre, strike, half length, aperture, lip depth, block displacement,
# kink offset & tangent change. Near the appropriate end each trace meets the
# parent sheet but terminates (no rectangular U-loops or full '+' crossings).
const CROSS := [
	[-16.38,4.20,.095,1.42837,.024,.043,.17,-.32,-.13,0,-1],
	[-9.90,4.00,-.150,1.24683,.031,.052,.29,.05,.15,0,1],
	[-4.22,3.95,.110,1.17969,.018,.045,.095,-.32,.19,1,1],
	[6.00,5.60,-.105,1.25708,.022,.068,.26,-.15,-.15,2,-1],
	[12.77,3.50,.145,1.55509,.025,.046,.19,.07,.14,3,1]]
# Scar on the right of the water and a few separate left shoulder spalls;
# center, (full width, full height), normal retreat (m), facet strike.
const SPALL := [
	[1.39,1.04,.78,.36,.060,.31],[1.95,1.57,1.18,.48,.073,-.32],
	[1.52,2.33,1.08,.55,.086,.26],[1.80,3.38,.71,.46,.060,-.18],
	[1.60,4.33,.86,.50,.064,.24],[2.01,5.10,1.06,.63,.088,-.37],
	[2.46,2.11,.89,.47,.066,.36],[3.63,2.80,1.21,.58,.091,-.21],
	[4.40,3.81,.72,.44,.060,.42],[3.23,4.53,1.37,.71,.078,.22],
	[5.07,2.55,.98,.60,.081,-.29],[6.58,3.33,.68,.41,.051,.37],
	[-4.65,6.90,1.29,.63,.079,-.23],[-9.76,3.04,.89,.45,.064,.39],
	[-14.69,5.45,1.47,.76,.079,.21],[10.42,4.91,1.25,.47,.055,.32]]
# Geological survey control strips. Infer whole planar facets by barycentric
# interpolation, never by a rounded kernel. The three signed profiles are the
# washed foot, the break and the crest. No image-normal detail is displaced.
const C_X:=[-20.30,-16.90,-12.65,-8.31,-4.95,-1.42,1.34,4.75,8.91,13.43,17.05,20.30]
const C_Y:=[3.6,4.58,4.21,5.45,3.86,4.46,4.15,4.83,3.58,5.36,4.34,3.98]
const C_Z0:=[3.92,4.22,3.12,4.39,3.05,3.24,2.74,1.82,2.60,3.78,3.03,3.25]
const C_Z1:=[3.15,3.61,2.21,4.00,2.55,2.92,2.10,.69,2.02,3.33,1.99,2.81]
const C_Z2:=[3.09,2.72,2.03,3.52,2.72,3.14,2.14,.54,1.22,2.15,2.57,2.54]
static func _plain_curve(x:float,xx:Array,yy:Array)->float:
	var i:=clampi(xx.bsearch(x)-1,0,xx.size()-2)
	return lerpf(float(yy[i]),float(yy[i+1]),clampf((x-float(xx[i]))/(float(xx[i+1])-float(xx[i])),0.,1.))
static func _top(x:float)->float:
	var base:=_plain_curve(x,H_X,H_Y)
	# Lower, obliquely retreating right wall leaves the overflow visible from the bank.
	return base+smoothstep(2.,4.8,absf(x))*(.072*_planar_grain(x*.48+3.,.55)+.031*_planar_grain(x*.93,-.84))
static func _facet(x:float,y:float)->float:
	var k:=clampi(C_X.bsearch(x)-1,0,C_X.size()-2)
	var xa:float=C_X[k];var xb:float=C_X[k+1];var u:=clampf((x-xa)/(xb-xa),0.,1.)
	var mid:=lerpf(C_Y[k],C_Y[k+1],u)
	var bot_a:float=-1.64;var bot_b:=bot_a;var top_a:float=C_Y[k];var top_b:float=C_Y[k+1]
	var za:float=C_Z0[k];var zb:float=C_Z0[k+1];var zc:float=C_Z1[k];var zd:float=C_Z1[k+1]
	if y>mid:
		bot_a=C_Y[k];bot_b=C_Y[k+1];top_a=_top(xa);top_b=_top(xb)
		za=C_Z1[k];zb=C_Z1[k+1];zc=C_Z2[k];zd=C_Z2[k+1]
	# Two broad faces meeting on a fracture diagonal; each evaluates an exact plane in (x,y).
	if k%3!=1:
		var diag:=lerpf(bot_a,top_b,u)
		if y<diag:return lerpf(za,zd,u)+(y-diag)*(zd-zb)/maxf(.01,top_b-bot_b)
		return lerpf(za,zd,u)+(y-diag)*(zc-za)/maxf(.01,top_a-bot_a)
	var dia:=lerpf(top_a,bot_b,u)
	if y<dia:return lerpf(zc,zb,u)+(y-dia)*(zc-za)/maxf(.01,top_a-bot_a)
	return lerpf(zc,zb,u)+(y-dia)*(zd-zb)/maxf(.01,top_b-bot_b)
static func _fracture_line(j:Array,along:float)->float:
	# Piecewise straight strike changes: no endless sinusoid and no full-width rail.
	return float(j[2])*along+float(j[8])*(maxf(0.,along-float(j[7]))-maxf(0.,-float(j[7])))
static func _aperture(j:Array,along:float)->float:
	var half:float=j[3]
	var t:=clampf(along/half,-1.,1.)
	# A single widened flake locally occupies <=16% of total trace length.
	var spall_center:=.38*sin(float(j[0])*.41+float(j[1]))
	var local:=1.-smoothstep(.045,.15,absf(t-spall_center))
	var taper:=1.-smoothstep(.73,1.,absf(t))
	return maxf(.003,(float(j[4])+.092*local)*taper)
static func _signed_profile(d:float,width:float,depth:float,step_offset:float)->float:
	# One-sided break instead of an excavated, symmetric trench. Distinct
	# edges at -0.5w and +0.5w hold the lip in the actual tessellation.
	var hw:=width*.5
	var t:=clampf((d+hw)/width,0.,1.)
	var return_face:=lerpf(0.,step_offset,t)
	# The sheltered underside is shallow and asymmetric, not a U-shaped cut.
	return_face-=depth*maxf(0.,1.-absf(t-.20)/.20)
	# Unequal broad faces (not raised rails); displaced plane rolls back over
	# roughly two metres with a straight secondary attitude.
	return return_face*(1.-clampf((d-hw)/1.7,0.,1.))
# Two weathered returns picked from the west/front survey. Keep the parent
# sheet and its T junction; let the small cross fracture lose relief near
# its free end rather than extruding an entire flat-sided polygon.
static func _worn_cross(j:Array,along:float)->float:
	var cx:float=j[0]
	if cx==-9.90:
		# West: a shallow oblique arris survives low down, feathering into
		# the large face instead of boxing in a square slab.
		return .12+.27*(1.-smoothstep(.08,.63,absf(along+.42)))
	if cx==6.00:
		# East: retain a short toe near the joined end, not a single deep
		# gutter running from crown to sheet.
		return .15+.35*(1.-smoothstep(.06,.57,absf(along+.79)))
	return 1.
static func _break_at(p:Vector2,j:Array,vertical:bool)->float:
	var dx:=p.x-float(j[0]);var dy:=p.y-float(j[1])
	var along:=dy if vertical else dx
	var d:=((dx if vertical else dy)-_fracture_line(j,along))/sqrt(1.+float(j[2])*float(j[2]))
	var active:=1.-smoothstep(float(j[3])*.78,float(j[3]),absf(along))
	if vertical:
		# Signed end is the parent sheet intersection. The opposing, free tip
		# feathers; the joined tip terminates at the actual sheet trace.
		var signed:=along*float(j[10])
		if signed>0.:
			active=1.-smoothstep(float(j[3])-.045,float(j[3])+.012,signed)
	if vertical and (float(j[0])==-9.90 or float(j[0])==6.00):
		var worn:=_worn_cross(j,along)
		# Spread the retreat of the higher side over a sloping worn face.
		# At the parent-sheet endpoint the faint line can still meet the sheet,
		# but the raised block above it cannot end in a perpendicular crossbar.
		var aperture:=_aperture(j,along)
		var eased:=1.-smoothstep(.0,.32,d)
		var bevel:=.075*(1.-worn)*eased
		var plate_end:=1.-smoothstep(.76,1.,along*float(j[10])/float(j[3]))
		var profile:=_signed_profile(d,aperture+bevel,float(j[5])*worn,float(j[6])*worn*plate_end)
		return active*profile
	return active*_signed_profile(d,_aperture(j,along),float(j[5]),float(j[6]))
static func _spall(q:Vector2,j:Array)->float:
	var dx:=q.x-float(j[0]);var dy:=q.y-float(j[1]);var a:=dx+float(j[5])*dy;var b:=dy-.14*dx
	var u:=a/(.5*float(j[2]));var v:=b/(.5*float(j[3]))
	var edge:=maxf(absf(u),maxf(absf(.22*u+.99*v),absf(-.85*u+.49*v)))
	var k:=1.-smoothstep(.82,1.04,edge)
	# Shelly planar socket with a thin retained lip at its lower edge.
	return -float(j[4])*k*(.82+.15*u+.14*v)+.014*(1.-smoothstep(.10,.25,absf(edge-.93)))*smoothstep(-.16,.78,-v)
static func _shelf_top(x:float)->float:
	# East-to-west relief .88m across a .65m wide sloping shoulder.
	return 4.65+.88*(clampf((x+.75)/.65,0.,1.)-.5)
static func _shelf(x:float,y:float)->float:
	# Worn left half catches the apron; the right half falls uninterrupted.
	# Opposite (upper and lower) faces have different dips and return into one rock.
	var reach:=smoothstep(-1.62,-1.15,x)*(1.-smoothstep(.03,.21,x))
	var h:=_shelf_top(x);var d:=y-h
	var lip:=clampf(1.+d/.86,0.,1.) if d<0. else clampf(1.-d/.22,0.,1.)
	return .73*reach*lip
static func _z(x:float,y:float)->float:
	var q:=Vector2(x,y);var h:=_top(x);var u:=clampf(y/h,0.,1.)
	# Smooth scouring is confined to the wet chute (+/-2 m) or first metre above the pool.
	# The abrupt .29m low-wall blend produced an unnatural straight
	# underwater-looking undercut. Keep the live chute intact, but on the
	# dry eastern wing blend through a broad sloping toe with irregular height.
	var dry_y:=smoothstep(.73,1.02,y)
	var toe_mix:=smoothstep(2.25,3.25,x)
	var toe_height:=.15*sin(.91*x+.7)+.11*sin(1.73*x-.2)
	dry_y=lerpf(dry_y,smoothstep(-.16+toe_height,1.64+toe_height,y),toe_mix)
	var dry:=smoothstep(1.30,2.03,absf(x))*dry_y
	var rz:=_curve(x,R_X,R_Z)+.059*_wave(x,y)
	rz+=1.13*(1.-smoothstep(-1.00,1.08,y))-.29*_bell((y-.64)/.41)
	rz-=.26*_bell(x/(1.1+.26*(1.-u)))*(1.-smoothstep(.81,.99,u))
	# A modest east-side retreat opens the fishing-side sightline without
	# altering the central approach notch.
	rz-=.11*_bell((x-1.84)/.63)*smoothstep(1.1,2.6,y)*(1.-smoothstep(5.6,6.15,y))
	var stone:=_facet(x,y)
	# Local lips terminate at the next release plane. No field of noise covering broad surfaces.
	for j:Array in SHEET:stone+=_break_at(q,j,false)
	for j:Array in CROSS:stone+=_break_at(q,j,true)
	var flake:=0.
	for j:Array in SPALL:flake+=_spall(q,j)
	# Weathered lip just outside the flowing sheet: do not engrave a stack
	# of tiny identical sockets into the same shoulder.
	flake*=1.-.75*smoothstep(1.55,1.88,x)*(1.-smoothstep(2.55,3.12,x))
	# Two or three shallow, dissimilar detachments per large plane; capture
	# them at broad facet scale, not via an embossed grid of narrow borders.
	var k:=clampi(C_X.bsearch(x)-1,0,C_X.size()-2)
	var l:float=C_X[k];var r:float=C_X[k+1];var middle:float=C_Y[k]
	for i in 3:
		var sx:=lerpf(l,r,.23+.27*i)+.12*_hash(k,i)
		var sy:=middle+(.66+.52*_hash(k+3,i))*float(1 if i%2==0 else -1)
		var scar:=[sx,sy,.85+.26*_hash(k,i+4),.52+.16*_hash(k+5,i),.044+.021*_hash(k,i+9),.36*_hash(k+12,i)]
		flake+=_spall(q,scar)
	# Lean the broad left shoulder into the stream; the .73m shelf remains
	# its own short projection off this continuous face, not a slab sticking
	# out from a hollow. At the inlet/foot this support fades completely.
	var shoulder:=.50*smoothstep(-1.70,-1.04,x)*(1.-smoothstep(-.05,.14,x))*smoothstep(1.70,3.72,y)*(1.-smoothstep(4.72,6.05,y))
	return lerpf(rz,stone,dry)+shoulder+_shelf(x,y)+flake*smoothstep(.91,1.25,absf(x))*smoothstep(.38,.83,y)
static func _radius(x:float)->float:
	var wet:=1.-smoothstep(1.70,2.10,absf(x))
	return lerpf(.037+.016*sin(.72*x+.23),.285+.063*sin(1.24*x),wet)
static func _stations()->PackedFloat32Array:
	var a:=PackedFloat32Array()
	for i in ALONG_N+1:
		var x:=WIDTH*(float(i)/ALONG_N-.5);var keep:=true
		for f:Array in CROSS:
			if absf(x-float(f[0]))<.18:keep=false
		if keep:a.append(x)
	for f:Array in CROSS:
		# Reference offsets remapped to actual local physical aperture in _world_x.
		for j:float in [-.17,-.070,-.028,0.,.028,.070,.17]:a.append(float(f[0])+j)
	# Keep the notch and the edge of the half-shelf explicit on every model tier.
	for x:float in [-1.59,-1.34,-1.18,-1.05,-.88,-.65,-.29,-.065,.06,.17,.63,.91,1.09,1.19,1.49]:
		var nearest:=4.
		for old_x in a:nearest=minf(nearest,absf(x-old_x))
		if nearest>.035:a.append(x)
	a.sort();return a
static func _world_x(station:float,y:float)->float:
	# Column strips track straight counter-joints instead of subsampling away 3–12 cm apertures.
	var dx:=0.
	for f:Array in CROSS:
		var off:=station-float(f[0]);var d:=absf(off)
		var along:=y-float(f[1])
		var w:=1.-smoothstep(.17,2.10,d)
		var active:=1.-smoothstep(float(f[3]),float(f[3])+.7,absf(along))
		var actual:=.5*_aperture(f,along)*sqrt(1.+float(f[2])*float(f[2]))
		var local_offset:=signf(off)*lerpf(0.,actual,d/.070) if d<=.070 else signf(off)*lerpf(actual,.17,clampf((d-.070)/.10,0.,1.))
		var shift:=clampf(_fracture_line(f,along),-.64,.64)*active
		dx+=w*shift+(local_offset-off)*(1. if d<=.17 else 0.)*active
	return station+dx
static func _track(x:float,upper:bool)->Vector2:
	var h:=_top(x);var y:=h*(.68 if upper else .38);var w:=.09
	for j:Array in (([SHEET[1],SHEET[3]]) if upper else ([SHEET[0],SHEET[2]])):
		var d:=x-float(j[0]);var wt:=1.-smoothstep(float(j[3]),float(j[3])+.95,absf(d))
		y=lerpf(y,float(j[1])+_fracture_line(j,d),wt)
		w=lerpf(w,_aperture(j,d)*sqrt(1.+float(j[2])*float(j[2])),wt)
	if not upper:
		# There is no shelf on the east. Distribute the inherited high sampling
		# rows gradually over the dry shoulder; the old fast bend drove thin
		# V triangles in front projection. Preserve every wet column verbatim.
		var profile_x:=absf(x)
		if x>1.55:profile_x=1.55+.36*(x-1.55)
		y=lerpf(y,_shelf_top(x),1.-smoothstep(1.15,1.92,profile_x))
	return Vector2(y,w)
static func _row(y0:float,y1:float,j:int,a:int,b:int)->float:return lerpf(y0,y1,float(j-a)/float(b-a))
static func _profile_y(x:float,j:int)->float:
	var h:=_top(x);var a:=_track(x,false);var b:=_track(x,true)
	# Preserve the higher, diagonal shelf sampling even where the chute is
	# only 6.2m tall. Above it the two dry-row tracks are redundant; avoid
	# folding the final row back under the curved brim.
	var min_gap:=lerpf(.54,.74,smoothstep(1.35,2.05,absf(x)))
	var max_upper:=h-_radius(x)-.23
	a.x=clampf(a.x,.61,minf(h-1.03,max_upper-min_gap));b.x=clampf(b.x,a.x+min_gap,max_upper)
	var off:=[-.21,-.03-a.y*.5,-a.y*.5,-a.y*.30,0.,a.y*.18,a.y*.5,.03+a.y*.5,.21]
	if j<=27:return _row(-1.64,a.x-.21,j,0,27)
	if j<=35:return a.x+float(off[j-27])
	if j<=53:return _row(a.x+.21,b.x-.21,j,35,53)
	if j<=61:
		off=[-.21,-.03-b.y*.5,-b.y*.5,-b.y*.30,0.,b.y*.18,b.y*.5,.03+b.y*.5,.21]
		return b.x+float(off[j-53])
	return _row(b.x+.21,h-_radius(x),j,61,FRONT_N)
static func _surf(station:float,j:int,xc:float,fz:float,world)->Vector3:
	var x:=station
	if j<=FRONT_N:
		var y:=_profile_y(x,j)
		for pass_i in 6:
			x=_world_x(station,y);y=_profile_y(x,j)
		var front_z:=fz+_z(x,y)+.69*(1.-smoothstep(-1.55,.05,y))
		# The connected skirt is seated on both analytic and rendered terrain;
		# extend the bottom only, not the wetted flow profile.
		var required:=_drawn_floor(world,xc+x,front_z)-.36
		if y<-.15:
			y-=maxf(0.,-1.64-required)*(1.-smoothstep(-1.64,-.15,y))
		return Vector3(xc+x,y,front_z)
	x=_world_x(station,_top(x));x=_world_x(station,_top(x))
	var h:=_top(x);var rad:=_radius(x);var face:=_z(x,h-rad)
	if j<=FRONT_N+RIM_N:
		var a:=(j-FRONT_N)*PI*.5/RIM_N
		return Vector3(xc+x,h-rad+rad*sin(a),fz+face-rad*(1.-cos(a)))
	var u:=float(j-FRONT_N-RIM_N)/CAP_N
	var edge:=fz+face-rad;var back:=fz-7.75+.35*sin(x*.55);var z:=lerpf(edge,back,u)
	var rel:=x-.26*sin(u*4.1)*smoothstep(.0,.48,u)
	var channel:=1.-smoothstep(1.08,2.15,absf(rel))
	var y:=lerpf(h,_top(rel),smoothstep(.0,.18,u))+.31*sin(PI*u)*(1.-channel)+u*.24*channel
	if channel<1.:
		var pplane:=maxf(-.20,.30-.11*absf(rel-10.2)-.04*absf(z+35.3))+maxf(-.16,.23-.141*absf(rel+7.6)+.028*(z+34.7))
		y+=smoothstep(0.,.24,u)*(1.-channel)*(pplane+.08*_planar_grain(rel*.48,z*.29))
	return Vector3(xc+x,lerpf(y,float(world.height(x+xc,z))-.24,smoothstep(.69,1.,u)),z)

static func _mesh(skin:Array)->ArrayMesh:
	var out:=ArrayMesh.new();out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,skin[0],[],skin[1]);return out
## [arrays, lods] of one closed skin.
static func _make(p:PackedVector3Array,idx:PackedInt32Array,xc:float,stone_foot:bool,lods:Dictionary={})->Array:
	var n:=PackedVector3Array();n.resize(p.size())
	var uv:=PackedVector2Array();uv.resize(p.size())
	var tint:=PackedColorArray();tint.resize(p.size())
	for i in range(0,idx.size(),3):
		var a:=idx[i];var b:=idx[i+1];var c:=idx[i+2]
		var q:=(p[c]-p[a]).cross(p[b]-p[a])
		n[a]+=q;n[b]+=q;n[c]+=q
	for i in p.size():
		n[i]=n[i].normalized();uv[i]=Vector2(p[i].x,p[i].y-.32*p[i].z)
		var pos:=p[i];var rel:=pos.x-xc
		var ridges:=0.
		for j:Array in CROSS:
			var d:=absf(rel-float(j[0])-_fracture_line(j,pos.y-float(j[1])))
			ridges=maxf(ridges,(1.-smoothstep(.006,.055,d))*(1.-smoothstep(float(j[3])*.77,float(j[3]),absf(pos.y-float(j[1]))))*_worn_cross(j,pos.y-float(j[1])))
		for j:Array in SHEET:
			var d:=absf(pos.y-float(j[1])-_fracture_line(j,rel-float(j[0])))
			ridges=maxf(ridges,(1.-smoothstep(.006,.055,d))*(1.-smoothstep(float(j[3])*.77,float(j[3]),absf(rel-float(j[0])))))
		var upper:=smoothstep(3.4,8.4,pos.y);var shelf:=smoothstep(.35,.86,n[i].y)
		var normgrain:=.5+.5*_planar_grain(pos.x*.48+pos.z*.31,pos.y*.59-pos.z*.22)
		var growth:=clampf((.12*shelf+.84*ridges+.65*upper*shelf)*(.65+.35*normgrain),0.,1.)
		var lichen:=clampf((.14+.68*shelf+.36*ridges)*smoothstep(.68,2.25,pos.y)*(.3+.7*normgrain),0.,1.)
		if stone_foot:growth=.13*shelf*normgrain;lichen=.19*shelf*normgrain
		tint[i]=Color(.92-.57*ridges,growth,lichen,1.)
	var a:=[];a.resize(Mesh.ARRAY_MAX);a[Mesh.ARRAY_VERTEX]=p;a[Mesh.ARRAY_NORMAL]=n
	a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_COLOR]=tint;a[Mesh.ARRAY_INDEX]=idx
	return [a,lods]
static func _gridtri(ix:PackedInt32Array,a:int,b:int,c:int,d:int,flip:bool)->void:
	if flip:ix.append_array(PackedInt32Array([a,c,b,b,c,d]))
	else:ix.append_array(PackedInt32Array([a,d,b,a,c,d]))
static func _mass(world,xc:float,fz:float)->Array:
	var p:=PackedVector3Array();var ix:=PackedInt32Array()
	var stations:=_stations()
	var stride:=stations.size()
	for j in range(FRONT_N+RIM_N+CAP_N+1):
		for i in stride:
			p.append(_surf(stations[i],j,xc,fz,world))
			if j>0 and i>0:
				var d:=j*stride+i;var a:=d-stride-1
				_gridtri(ix,a,a+1,d-1,d,(i+2*j)%3==0)
	# Complete the hidden back, underside and both ends. The source is an
	# actual closed connected rock, even in the stripped full-orbit view.
	var rows:=FRONT_N+RIM_N+CAP_N+1
	var rim:=p.size()
	for i in stride:
		var t:=p[(rows-1)*stride+i]
		p.append(Vector3(t.x,minf(-3.12,p[i].y-.30),t.z))
		if i:
			var e:=(rows-1)*stride+i-1;var d:=rim+i
			_gridtri(ix,e,e+1,d-1,d,false)
			_gridtri(ix,d-1,d,i-1,i,true)
	for side in [0,1]:
		var ends:=PackedInt32Array();var poly:=PackedVector2Array()
		var offset:=0 if side==0 else stride-1
		for row in rows+1:
			var at:=row*stride+offset
			ends.append(at);poly.append(Vector2(p[at].z,p[at].y))
		var tri:=Geometry2D.triangulate_polygon(poly)
		assert(tri.size()==(ends.size()-2)*3,"Non-simple massif end")
		for j in range(0,tri.size(),3):
			var ia:=ends[tri[j]];var ib:=ends[tri[j+1]];var ic:=ends[tri[j+2]]
			var nx:float=(p[ic]-p[ia]).cross(p[ib]-p[ia]).x
			if (nx>0.)==(side==1):ix.append_array(PackedInt32Array([ia,ib,ic]))
			else:ix.append_array(PackedInt32Array([ia,ic,ib]))
	var special:=PackedInt32Array()
	for i in stride:
		var x:float=stations[i]
		if absf(x)<1.65:special.append(i)
		else:
			for j:Array in CROSS:
				if absf(x-float(j[0]))<.012:special.append(i)
	var change:Dictionary=preload("res://maps/photoreal/mist/MistFallsMeshLOD.gd").mass(p,stride,rows,FRONT_N,RIM_N,special,PackedInt32Array([27,31,35,53,57,61]))
	return _make(p,ix,xc,false,change)
static func _rounded(p:PackedVector3Array,ix:PackedInt32Array,center:Vector3,size:Vector3,yaw:float,serial:int)->void:
	var nx:=24;var ny:=13
	var ring:=p.size();var spin:=Basis(Vector3.UP,yaw)
	for j in range(1,ny):
		var phi:=PI*j/ny
		for i in nx:
			var theta:=TAU*i/nx
			var v:=Vector3(sin(phi)*cos(theta),cos(phi),sin(phi)*sin(theta))
			var n:=.025*sin(3.1*theta+serial)*sin(phi)*sin(4.*phi+.4)+.024*sin(3.*phi-.6*theta+serial)*sin(phi)
			var core:=Vector3(signf(v.x)*pow(absf(v.x),.80),signf(v.y)*pow(absf(v.y),.80),signf(v.z)*pow(absf(v.z),.85))
			core.y-=.088*maxf(core.x*.8+core.z*.7,0.)*smoothstep(-.22,.58,core.y)
			core.x+=core.y*.17*sin(serial*1.28)
			core.z+=core.y*.08*cos(serial*.91)
			# Three oblique natural breaks truncate a rounded core. Their local
			# attitude/height changes per boulder rather than recolouring spheres.
			var n1:=Vector3(.46*sin(float(serial)+.27),.89,.49*cos(serial*1.84)).normalized()
			var n2:=Vector3(-.87,.32*cos(serial*.81),.45).normalized()
			var n3:=Vector3(.25,.0,-.95).normalized()
			for clip:Array in [[n1,.64+.08*sin(serial*2.2)],[n2,.77+.05*cos(serial)],[n3,.85]]:
				var np:Vector3=clip[0];var dist:=core.dot(np)-float(clip[1])
				if dist>-.055:
					var amount:=dist if dist>.055 else pow(dist+.055,2.)/.22
					core-=np*amount
			p.append(center+spin*((core*(1.+n))*size*.5))
			if j>1:
				var lower:=ring+(j-1)*nx+i;var next:=ring+(j-1)*nx+(i+1)%nx
				ix.append_array(PackedInt32Array([lower-nx,lower,next-nx,next-nx,lower,next]))
	var cap:=Vector3.ZERO
	for i in nx:cap+=p[ring+i]/float(nx)
	var top:=p.size();p.append(cap+Vector3.UP*size.y*.009)
	var bot:=p.size();p.append(center+Vector3(0,-.5*size.y,0))
	for i in nx:
		var ni:=(i+1)%nx;ix.append_array(PackedInt32Array([top,ring+i,ring+ni,bot,ring+(ny-2)*nx+ni,ring+(ny-2)*nx+i]))
static func _talus(world,xc:float,fz:float)->Array:
	var p:=PackedVector3Array();var ix:=PackedInt32Array()
	for i in FEET.size():
		var d:Array=FEET[i];var x:=xc+float(d[0]);var z:=fz+float(d[1])
		var y:float=world.height(x,z)+float(d[4])*.29
		var first:=p.size()
		_rounded(p,ix,Vector3(x,y,z),Vector3(d[2],d[4],d[3]),d[5],i+3)
		_seat_foot(world,p,first)
	var change:Dictionary=preload("res://maps/photoreal/mist/MistFallsMeshLOD.gd").feet(p,FEET.size(),24,13)
	return _make(p,ix,xc,true,change)
static func _node(world,n:StringName,shape:ArrayMesh,m:Material)->MeshInstance3D:
	var o:=MeshInstance3D.new();o.name=n;o.mesh=shape;o.material_override=m
	o.gi_mode=GeometryInstance3D.GI_MODE_STATIC;world.add_child(o);return o
## The rock is surveyed vertex by vertex and is the same every time.
static func _survey(world,xc:float,fz:float)->Dictionary:
	var face:=_mass(world,xc,fz);var talus:=_talus(world,xc,fz)
	var grid:Dictionary={}
	_front_grid(_mesh(face),grid,xc);_front_grid(_mesh(talus),grid,xc)
	return {"face":face,"talus":talus,"grid":grid,"stations":_stations().size()}
static func build(world,xc:float,fz:float,material:Material)->Dictionary:
	# _mouth uses the 25 cm skin grid; _bed and _exact cast against these
	# same two meshes. The flow can never probe invisible legacy rock.
	var made:Dictionary=world.keep('falls_massif',func()->Dictionary: return _survey(world,xc,fz))
	var face:=_node(world,"MistFallsBatholith",_mesh(made.face),material)
	var talus:=_node(world,"MistFallsFootGranite",_mesh(made.talus),material)
	return {"face":face,"mesh":talus,"grid":made.grid,"face_grid":Vector2i(made.stations,FRONT_N+RIM_N+CAP_N+1)}

static func _front_grid(shape:Mesh,grid:Dictionary,xc:float)->void:
	# This is the actual two-surface skin. Restricting the grid to the near
	# chute omits the back-closure triangles from the coarse grid silhouette.
	# Exact bed, rim and front contact still query both actual TriangleMeshes.
	var a:=shape.surface_get_arrays(0);var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	for p in v:
		if absf(p.x-xc)>4.5:continue
		var key:=Vector2i(floori(p.x/.25),floori(p.y/.25))
		grid[key]=maxf(float(grid.get(key,-INF)),p.z)
	for j in range(0,idx.size(),3):
		var p:=v[idx[j]];var q:=v[idx[j+1]];var t:=v[idx[j+2]]
		if minf(p.x,minf(q.x,t.x))>xc+3.5 or maxf(p.x,maxf(q.x,t.x))<xc-3.5:continue
		if minf(p.y,minf(q.y,t.y))>8.5 or maxf(p.y,maxf(q.y,t.y))<-.5:continue
		# No interpolation across the buried bottom/back. In the working corridor
		# the samples of large real frontal triangles fill sparsely populated cells.
		if (t-p).cross(q-p).z<=0.:continue
		var st:=ceili(maxf(p.distance_to(q),maxf(q.distance_to(t),t.distance_to(p)))/.16)
		if st<2:continue
		for u in range(st+1):
			for w in range(st-u+1):
				var at:=p+(q-p)*float(u)/st+(t-p)*float(w)/st
				var key:=Vector2i(floori(at.x/.25),floori(at.y/.25));grid[key]=maxf(float(grid.get(key,-INF)),at.z)

## A handful of living contacts, never a curtain covering the landform. Each
## foot is downcast against the finished triangles; a smooth wall is skipped.
static func seat_pockets(world,xc:float,fz:float,face:MeshInstance3D)->Dictionary:
	var wall:=face.mesh.generate_triangle_mesh();var sites:={"fern":[],"grass":[]}
	var anchors:=[[-17.22,4.5],[-15.68,4.76],[-12.44,4.08],[-10.31,4.7],[-8.40,6.71],[-7.45,6.45],[-4.97,5.86],[3.26,5.26],[4.65,4.63],[6.57,4.18],[8.95,3.26],[12.86,4.89],[15.76,6.11],[16.94,6.52]]
	for i in anchors.size():
		var k:Array=anchors[i];var px:float=xc+float(k[0]);var py:float=k[1]
		var front:=wall.intersect_segment(Vector3(px,py,fz+10.),Vector3(px,py,fz-6.))
		if front.is_empty():continue
		var best:={}
		for dz:float in [-.05,-.11,-.18,-.26,-.36,-.48]:
			var z:float=front.position.z+dz
			var down:=wall.intersect_segment(Vector3(px,py+.68,z),Vector3(px,py-.58,z))
			if down.is_empty() or down.normal.y<.41:continue
			if best.is_empty() or down.normal.y>best.normal.y:best=down
		if best.is_empty():continue
		var s:=.39+.14*(1.+sin(float(i)*1.99))
		var up:=Vector3.UP.lerp(best.normal,.23).normalized()
		var at:Vector3=best.position-up*.025
		var trans:=Transform3D((Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,i*2.39996)).scaled(Vector3.ONE*s),at)
		sites["grass" if i%3==0 else "fern"].append(trans)
	var cover:=preload("res://maps/photoreal/ScanCover.gd")
	for key:String in sites:
		if not sites[key].is_empty():cover.spread(world,key,sites[key],24.,105.,key=="fern")
	return sites


# Analytic bed_at and the displayed terrain need not agree between metre
# samples. The renderer's GroundPatch.level uses the same 00–11 diagonal as
# below. At least the shared lower pole must sit safely inside BOTH across LOD.
static func _drawn_floor(world,x:float,z:float)->float:
	var i:=floorf(x);var j:=floorf(z);var u:=x-i;var w:=z-j
	var h00:float=world.height(i,j);var h11:float=world.height(i+1.,j+1.)
	var tri:=0.
	if u>=w:
		var h10:float=world.height(i+1.,j);tri=h00+u*(h10-h00)+w*(h11-h10)
	else:
		var h01:float=world.height(i,j+1.);tri=h00+w*(h01-h00)+u*(h11-h01)
	return minf(tri,minf(world.height(x,z),world.drawn_height(x,z)))
static func _seat_foot(world,v:PackedVector3Array,first:int)->void:
	var bottom:Vector3=v[-1]
	var dy:=maxf(0.,bottom.y-_drawn_floor(world,bottom.x,bottom.z)+.075)
	if dy<=.0001:return
	for k in range(first,v.size()):v[k].y-=dy

