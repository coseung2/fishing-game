shader_type particles;
// renderer: forward_plus
// Deterministic ballistics, no billboard, no simulation textures. PARTICLE
// transform axes follow velocity, not VIEW. One system for pool + shelf.
render_mode disable_velocity;
uniform vec3 shelf_source=vec3(0.);
uniform float shelf_spray=0.;
float rnd(float x){return fract(sin(x*34.167+.731)*4375.331);}
void start(){
	float id=float(NUMBER%32749u)+float(RANDOM_SEED%997u);
	float s=rnd(id+.37);
	float k=rnd(id+1.85);
	float a=rnd(id+6.7)*6.283185;
	float flank=shelf_source.x>=0.?1.:-1.;
	float fork=step(.82,rnd(id+11.6))*shelf_spray;
	vec3 src=mix(vec3(cos(a)*.42, .08+s*.12, sin(a)*.23),shelf_source+vec3(flank*.020,0.,.024),fork);
	float flight=.43+.31*k;
	float hspeed=mix(.56+1.5*s,1.3+1.0*k,fork);
	VELOCITY=vec3(cos(a)*hspeed+fork*flank*.78, flight*4.75, (sin(a)*.66+.58)*hspeed);
	TRANSFORM[3]=vec4(src,1.);
	CUSTOM=vec4(0.,.010+.014*rnd(id+3.14),.48+.41*rnd(id+4.8),fork);
	COLOR=vec4(.64+.26*s,.74+.20*s,.77+.18*s,1.);
}
void process(){
	CUSTOM.x+=DELTA;
	VELOCITY.y-=9.81*DELTA;
	TRANSFORM[3].xyz+=VELOCITY*DELTA;
	float t=CUSTOM.x/CUSTOM.z;
	if(t>1. || TRANSFORM[3].y<-.025){ACTIVE=false;}
	vec3 up=normalize(VELOCITY+vec3(.0001,0.,0.));
	vec3 ref=abs(up.z)<.92?vec3(0.,0.,1.):vec3(1.,0.,0.);
	vec3 side=normalize(cross(up,ref));vec3 last=cross(side,up);
	float size=CUSTOM.y*(1.-smoothstep(.72,1.,t))+.0001;
	TRANSFORM[0].xyz=side*size;
	TRANSFORM[1].xyz=up*size*(1.05+.31*length(VELOCITY));
	TRANSFORM[2].xyz=last*size;
}
