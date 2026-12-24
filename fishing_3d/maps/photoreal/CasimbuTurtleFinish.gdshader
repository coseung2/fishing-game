// renderer: forward_plus
// Tracaja (Podocnemis unifilis), Casimbu only. Metre-local coordinates;
// distinct material roles share the one opaque physical finish.
shader_type spatial;
render_mode depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 0: carapace; 1: plastron; 2: skin; 3: yellow head scale.
uniform int surface_role : hint_range(0, 3) = 0;

varying vec3 local_pos;
varying vec3 local_n;

void vertex() {
	local_pos = VERTEX;
	local_n = NORMAL;
}

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yxz + 19.19);
	return fract((p.x+p.y)*p.z);
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f*f*(3.0-2.0*f);
	float a = mix(hash31(i),hash31(i+vec3(1,0,0)),f.x);
	float b = mix(hash31(i+vec3(0,1,0)),hash31(i+vec3(1,1,0)),f.x);
	float c = mix(hash31(i+vec3(0,0,1)),hash31(i+vec3(1,0,1)),f.x);
	float d = mix(hash31(i+vec3(0,1,1)),hash31(i+vec3(1,1,1)),f.x);
	return mix(mix(a,b,f.y),mix(c,d,f.y),f.z);
}

float aa_groove(float dist_m, float width_m) {
	// At distance, narrow grooves fade gracefully rather than shimmer.
	float aa = max(fwidth(dist_m), 0.00025);
	return (1.0-smoothstep(width_m,width_m+aa,abs(dist_m))) *
		(1.0-smoothstep(width_m*1.8,width_m*5.0,aa));
}

void scute_candidate(vec2 q, vec2 c, float id, inout vec4 data, inout vec2 nearest) {
	// Anatomical row centres, not an unconstrained Voronoi scatter.
	vec2 delta = (q-c)*vec2(1.0,1.13);
	float d = length(delta);
	if (d < data.x) {
		data.y=data.x;
		data.x=d;
		data.z=id;
		nearest=c;
	} else if (d < data.y) {
		data.y=d;
	}
}

void carapace(vec3 p, out vec3 color, out float rough, out float height, out float ao) {
	// Existing mesh actual bounds: X +/-0.124m, Z +/-0.180m.
	// Five vertebral centres and four paired pleural centres between
	// them, plus marginal scutes along the existing rim.
	vec2 q = p.xz/vec2(0.124,0.180);
	float warp = value_noise(p*46.0)-0.5;
	vec2 q_w = q + vec2(warp, value_noise(p*57.0+vec3(3.0))-0.5)*0.034;
	vec4 near_data = vec4(100.0,100.0,0.0,0.0);
	vec2 centre=vec2(0.0);
	for (int j=0;j<5;j++) {
		float k=float(j);
		scute_candidate(q_w,vec2(0.0,-0.76+k*0.38),k,near_data,centre);
	}
	for (int j=0;j<4;j++) {
		float k=float(j);
		float z=-0.60+k*0.40;
		float side=0.58-0.035*abs(z);
		scute_candidate(q_w,vec2(-side,z),5.0+k,near_data,centre);
		scute_candidate(q_w,vec2(side,z),9.0+k,near_data,centre);
	}
	float r=length(q);
	float az=atan(q.y,q.x);
	float inner_rim=0.815+0.018*sin(az*7.0)+0.009*sin(az*13.0+0.6);
	float margin=smoothstep(inner_rim-0.012,inner_rim+0.012,r);
	float boundary=aa_groove((near_data.y-near_data.x)*0.058,0.00075);
	float rim_line=aa_groove((r-inner_rim)*0.115,0.00085);
	float sector=(az+3.14159265)*3.8197186 + 0.10*sin(az*5.0);
	float edge_distance=min(fract(sector),1.0-fract(sector))*0.030;
	float margin_line=aa_groove(edge_distance,0.0007)*margin;
	float seam=max(max(boundary*(1.0-margin),rim_line),margin_line);
	// Growth annuli belong to the individual scute, not the shell as a
	// whole. Interrupted, shallow keratin texture: several fine grooves.
	float growth_phase=near_data.x*19.0+warp*0.28;
	float margin_phase=length(vec2((r-inner_rim)*2.1,(fract(sector)-0.5)*0.55))*12.0+warp*0.25;
	growth_phase=mix(growth_phase,margin_phase,margin);
	float growth=pow(0.5+0.5*cos(growth_phase*6.2831853),9.0);
	growth*=1.0-smoothstep(0.25,0.80,fwidth(growth_phase));
	growth*=1.0-0.75*seam;
	float plate_id=mix(near_data.z,13.0+floor(sector),margin);
	float plate=hash31(vec3(plate_id,4.0,0.7));
	float cloud=value_noise(p*35.0)*0.75+value_noise(p*91.0)*0.25;
	float fine=value_noise(p*390.0);
	float dust=smoothstep(0.61,0.83,value_noise(p*25.0+vec3(9.0))*0.75+value_noise(p*82.0)*0.25);
	float low_side=1.0-smoothstep(0.04,0.10,p.y);
	float mud=dust*(0.40+0.60*low_side);
	// Values here are linear reflectances: dark umber / gray olive,
	// rather than green paint. Nonmetallic rough keratin.
	color=mix(vec3(0.033,0.037,0.023),vec3(0.075,0.080,0.047),0.3*plate+0.7*cloud);
	color=mix(color,vec3(0.090,0.080,0.045),mud*0.75);
	color*=1.0-0.48*seam-0.16*growth;
	color*=0.92+0.16*fine;
	// Very narrow, age-muted lower yellow edge, not a neon stripe.
	float lower_band=margin*(1.0-smoothstep(0.030,0.048,p.y))*smoothstep(0.011,0.020,p.y);
	color=mix(color,vec3(0.220,0.170,0.075)*(0.68+0.32*cloud),lower_band*0.86*(1.0-0.55*seam));
	rough=clamp(0.78+0.13*cloud+0.10*mud+0.035*seam,0.76,0.99);
	height=0.00034*cloud+0.00013*fine-0.00058*seam-0.00020*growth;
	ao=clamp(1.0-0.28*seam-0.07*growth,0.60,1.0);
}

void plastron(vec3 p, out vec3 color, out float rough, out float height, out float ao) {
	float grain=value_noise(p*130.0);
	float stain=smoothstep(0.40,0.78,value_noise(p*38.0+vec3(8.0,1.0,3.0)));
	float crossline=abs(p.z-round(p.z/0.046)*0.046);
	float seam=max(aa_groove(p.x,0.00075),aa_groove(crossline,0.00060));
	color=mix(vec3(0.205,0.151,0.063),vec3(0.095,0.071,0.042),stain*0.80);
	color*=0.90+0.20*grain;
	color*=1.0-0.40*seam;
	rough=clamp(0.84+0.12*grain,0.80,0.98);
	height=0.00015*grain-0.00035*seam;
	ao=1.0-0.20*seam;
}

float skin_cell(vec2 p) {
	// Staggered fine polygon scales, physical spacing about 3–5 mm.
	vec2 q=p*vec2(265.0,230.0);
	q.x+=0.5*mod(floor(q.y),2.0);
	vec2 f=abs(fract(q)-0.5);
	float edge=0.5-max(f.y,f.x*0.87+f.y*0.50);
	float width=max(fwidth(edge),0.035);
	return (1.0-smoothstep(0.025,0.11+width,edge))*(1.0-smoothstep(0.16,0.57,width));
}

void skin(vec3 p, vec3 n, bool mark, out vec3 color, out float rough, out float height, out float ao) {
	vec3 weights=pow(abs(n),vec3(5.0));
	weights/=max(dot(weights,vec3(1.0)),0.001);
	float scales=dot(weights,vec3(skin_cell(p.yz),skin_cell(p.xz),skin_cell(p.xy)));
	float cloud=value_noise(p*64.0);
	float fine=value_noise(p*410.0);
	float dark=value_noise(p*30.0+vec3(1.0,12.0,0.0));
	color=mix(vec3(0.035,0.040,0.024),vec3(0.066,0.075,0.044),cloud*0.75+dark*0.25);
	// Yellow is confined to actual existing closed head-mark geometry.
	if (mark) {
		color=mix(vec3(0.24,0.17,0.039),vec3(0.38,0.28,0.075),cloud);
	}
	color*=1.0-0.30*scales;
	color*=0.90+0.18*fine;
	rough=clamp(0.85+0.10*cloud+0.04*scales,0.82,0.99);
	height=0.00018*cloud+0.00010*fine-0.00027*scales;
	ao=1.0-0.12*scales;
}

void fragment() {
	vec3 color;
	float rough;
	float height;
	float occ;
	if (surface_role==0) {
		carapace(local_pos,color,rough,height,occ);
	} else if (surface_role==1) {
		plastron(local_pos,color,rough,height,occ);
	} else {
		skin(local_pos,normalize(local_n),surface_role==3,color,rough,height,occ);
	}
	ALBEDO=color;
	ROUGHNESS=rough;
	METALLIC=0.0;
	SPECULAR=0.12;
	AO=occ;
	AO_LIGHT_AFFECT=0.28;
	// Derivative bump on the actual view-space surface. No mesh
	// displacement, no depth or transparency writes, no lighting hacks.
	vec3 n=normalize(NORMAL);
	vec3 px=dFdx(VERTEX);
	vec3 py=dFdy(VERTEX);
	vec3 r1=cross(py,n);
	vec3 r2=cross(n,px);
	float det=dot(px,r1);
	vec3 grad=dFdx(height)*r1+dFdy(height)*r2;
	if (abs(det)>1e-12) {
		NORMAL=normalize(n-sign(det)*clamp(length(grad)/abs(det),0.0,0.65)*grad/max(length(grad),1e-12));
	}
}
