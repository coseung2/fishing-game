shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
// The underside of the auction hall's upper floor: painted concrete that keeps
// the joints of its form boards, stained where water has come through, and
// darker the further it is from the open sides, along the beams and at the posts.
uniform vec3 paint:source_color=vec3(.60,.585,.545);
uniform vec2 centre=vec2(0.);
uniform vec2 reach=vec2(9.2,3.6);
uniform float beam_every=4.2;
varying vec3 wp;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);}
float h(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);}
float fbm(vec2 p){float s=0.,a=.5;for(int k=0;k<4;k++){s+=a*vn(p);p=p*2.03+7.1;a*=.5;}return s;}
void fragment(){
	vec2 at=wp.xz-centre;
	float under=smoothstep(.5,.9,-wn.y);
	vec3 col=paint*(.86+.28*fbm(at*.7))*(.95+.10*vn(at*60.));
	// Form boards, three hand-spans wide, no two struck quite level.
	float board=at.y/.62;
	float edge=min(fract(board),1.-fract(board))*.62;
	float seam=1.-smoothstep(.003,.003+max(.006,fwidth(at.y)*1.2),edge);
	col*=.96+.08*h(vec2(floor(board),floor(at.x/2.4+h(vec2(floor(board),3.))*2.)));
	col*=1.-.34*seam;
	// Leaks: a brown tide line round a paler dried pool, only here and there.
	float pool=fbm(at*.85+19.)+.16*(fbm(at*5.)-.5);
	float inside=smoothstep(.60,.63,pool),ring=inside*(1.-smoothstep(.63,.70,pool));
	col=mix(col,col*vec3(.90,.84,.74),inside*.7);
	col=mix(col,col*vec3(.66,.52,.38),ring*.75);
	// Paint let go of the concrete near them.
	float flake=smoothstep(.62,.66,.55*pool+.45*fbm(at*7.+4.)+.10*(vn(at*48.)-.5)+.03);
	col=mix(col,vec3(.235,.228,.21)*(.8+.4*vn(at*31.)),flake);
	// Soot of years of engines, thickest in the middle of a bay.
	col*=1.-.30*smoothstep(.42,.72,fbm(at*vec2(.9,1.7)+51.));
	// How much of the open sky, sea and floor it can see.
	vec2 in_from=reach-abs(at);
	float depth=min(in_from.x,in_from.y);
	float shade=mix(1.,.40,smoothstep(.0,3.1,depth));
	float beam=abs(mod(at.x+beam_every*.5,beam_every)-beam_every*.5)-.19;
	float along=1.-smoothstep(2.9,3.2,abs(at.y));
	shade*=1.-.46*along*exp(-max(beam,0.)/.22);
	float post=length(vec2(max(beam+.19,0.),abs(at.y)-2.9))-.28;
	shade*=1.-.35*exp(-max(post,0.)/.25);
	col*=mix(1.,shade,under);
	ALBEDO=col;ROUGHNESS=.93;SPECULAR=.18;
	AO=mix(1.,shade,under);AO_LIGHT_AFFECT=.35;
}
