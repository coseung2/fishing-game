shader_type particles;
// renderer: forward_plus
// Deterministic ballistics, no billboard, no simulation textures. PARTICLE
// transform axes follow velocity, not VIEW. One system for pool + shelf.
render_mode disable_velocity;
uniform vec3 shelf_source=vec3(0.);
uniform float shelf_spray=0.;
float rnd(float x){return fract(sin(x*34.167+.731)*4375.331);}
// Unit mesh diameter 2; radial 0.002..0.005 m = 4..10 mm. Install the
// final pose in *start* too: never render a one-frame unscaled sphere.
mat3 droplet_pose(vec3 velocity,float radius){
	vec3 axis=normalize(velocity+vec3(.00001,0.,0.));
	vec3 ref=abs(axis.z)<.92?vec3(0.,0.,1.):vec3(1.,0.,0.);
	vec3 lateral=normalize(cross(axis,ref));vec3 other=cross(lateral,axis);
	float streak=mix(3.,6.,smoothstep(.55,5.25,length(velocity)));
	return mat3(lateral*radius,axis*radius*streak,other*radius);
}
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
	CUSTOM=vec4(0.,.002+.003*rnd(id+3.14),.48+.41*rnd(id+4.8),fork);
	COLOR=vec4(vec3(.86+.09*s),mix(.55,.90,k));
	mat3 basis=droplet_pose(VELOCITY,CUSTOM.y);
	TRANSFORM[0]=vec4(basis[0],0.);TRANSFORM[1]=vec4(basis[1],0.);TRANSFORM[2]=vec4(basis[2],0.);
}
void process(){
	CUSTOM.x+=DELTA;
	VELOCITY.y-=9.81*DELTA;
	TRANSFORM[3].xyz+=VELOCITY*DELTA;
	float t=CUSTOM.x/CUSTOM.z;
	if(t>1. || TRANSFORM[3].y<-.025){ACTIVE=false;}
	mat3 basis=droplet_pose(VELOCITY,CUSTOM.y);
	TRANSFORM[0]=vec4(basis[0],0.);TRANSFORM[1]=vec4(basis[1],0.);TRANSFORM[2]=vec4(basis[2],0.);
	COLOR.a=(.64+.18*CUSTOM.w)*(1.-smoothstep(.74,1.,t));
}
