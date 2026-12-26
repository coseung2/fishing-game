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

void vertex(){
 float r=clamp(COLOR.r,0.0,1.0);
 float g=clamp(COLOR.g,0.0,1.0);
 float ph=phase_radians+(preview_time?TIME*3.1:0.0);
 float k=6.2831853*cycles_length;
 float envelope=smoothstep(0.02,0.55,r);
 float de=clamp((r-0.02)/0.53,0.0,1.0);
 float slope=travel_amplitude_m/max(body_length_m,0.001)*(6.0*de*(1.0-de)/0.53*sin(k*r-ph)+envelope*k*cos(k*r-ph));
 VERTEX.z+=travel_amplitude_m*envelope*sin(k*r-ph);
 // A small common sway and separate parapodial support; zero on body, pull held anterior end stays fixed.
 VERTEX.y+=min(0.00038,travel_amplitude_m*0.10)*g*envelope*sin(k*r-ph+1.2);
 NORMAL=normalize(vec3(NORMAL.x-slope*NORMAL.z,NORMAL.y,NORMAL.z));
 TANGENT=normalize(vec3(TANGENT.x,TANGENT.y,TANGENT.z+slope*TANGENT.x));
 BINORMAL=normalize(cross(NORMAL,TANGENT))*sign(dot(cross(NORMAL,TANGENT),BINORMAL));
}
void fragment(){
 vec3 masks=texture(orm_map,UV).rgb;
 ALBEDO=texture(cuticle,UV).rgb; // COLOR is data; never tint albedo.
 NORMAL_MAP=texture(relief,UV).rgb;NORMAL_MAP_DEPTH=0.65;
 ROUGHNESS=masks.g;AO=masks.r;METALLIC=0.0;SPECULAR=0.43;
}
