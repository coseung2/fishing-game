shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D cuticle : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float travel_amplitude_m : hint_range(0.0,0.006,0.0001) = 0.0;
uniform float phase_radians = 0.0;
uniform float cycles_length = 1.45;
uniform float body_length_m = 0.11255131;
uniform bool preview_time = false;
// Pull rig: this one worm is rebuilt from its own sampled centerline (head->tail)
// and stretched between the mud wall and the pinching left hand.
uniform float pull_rig = 0.0;
uniform float pull_thin = 0.0;
uniform float pull_taut = 0.0;
uniform float pull_exposed = -1.0;
uniform vec3 pull_centerline[65];
varying float pull_u;

vec3 pull_line(float u) {
	float f = clamp(u, 0.0, 1.0) * 64.0;
	int i = int(min(floor(f), 63.0));
	return mix(pull_centerline[i], pull_centerline[i + 1], f - float(i));
}

void vertex(){
	float r=clamp(COLOR.r,0.0,1.0);
	pull_u = r;
	float g=clamp(COLOR.g,0.0,1.0);
	float ph=phase_radians+(preview_time?TIME*3.1:0.0);
	float k=6.2831853*cycles_length;
	float envelope=smoothstep(0.02,0.55,r);
	float de=clamp((r-0.02)/0.53,0.0,1.0);
	float amp=travel_amplitude_m*(1.0-0.85*clamp(pull_taut,0.0,1.0));
	if(pull_rig>0.001){
		vec3 c=pull_line(r);
		vec3 c_head=pull_line(0.0);
		vec3 c_tail=pull_line(1.0);
		vec3 axis=normalize(c_tail-c_head+vec3(0.00001,0.0,0.0));
		vec3 rel=VERTEX-c;
		vec3 lat=rel-axis*dot(rel,axis);
		float prof=0.45+0.55*sin(3.14159265*r);
		float thin_k=1.0-clamp(pull_thin,0.0,0.85)*prof;
		vec3 nc=vec3(mix(c_head.x,c_tail.x,r),0.0,0.0);
		nc.y+=lat.y*thin_k;
		nc.z+=lat.z*thin_k;
		float env_p=smoothstep(0.0,0.45,r);
		nc.z+=amp*env_p*sin(k*r-ph);
		nc.y+=min(0.00038,amp*0.10)*g*env_p*sin(k*r-ph+1.2);
		VERTEX=nc;
		NORMAL=normalize(vec3(NORMAL.x,NORMAL.y*thin_k,NORMAL.z*thin_k));
		TANGENT=normalize(vec3(TANGENT.x,TANGENT.y,TANGENT.z*thin_k));
		BINORMAL=normalize(cross(NORMAL,TANGENT))*sign(dot(cross(NORMAL,TANGENT),BINORMAL));
	} else {
		float slope=amp/max(body_length_m,0.001)*(6.0*de*(1.0-de)/0.53*sin(k*r-ph)+envelope*k*cos(k*r-ph));
		VERTEX.z+=amp*envelope*sin(k*r-ph);
		// A small common sway and separate parapodial support; zero on body, pull held anterior end stays fixed.
		VERTEX.y+=min(0.00038,amp*0.10)*g*envelope*sin(k*r-ph+1.2);
		NORMAL=normalize(vec3(NORMAL.x-slope*NORMAL.z,NORMAL.y,NORMAL.z));
		TANGENT=normalize(vec3(TANGENT.x,TANGENT.y,TANGENT.z+slope*TANGENT.x));
		BINORMAL=normalize(cross(NORMAL,TANGENT))*sign(dot(cross(NORMAL,TANGENT),BINORMAL));
	}
}
void fragment(){
 if(pull_exposed>0.0 && pull_u<pull_exposed) discard;
 vec3 masks=texture(orm_map,UV).rgb;
 ALBEDO=texture(cuticle,UV).rgb; // COLOR is data; never tint albedo.
 NORMAL_MAP=texture(relief,UV).rgb;NORMAL_MAP_DEPTH=0.65;
 ROUGHNESS=masks.g;AO=masks.r;METALLIC=0.0;SPECULAR=0.43;
}
