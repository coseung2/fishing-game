shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Opaque authored vertex pigments; paint, bare zinc and patina remain distinct.
// Stable small-scale grain, not a grime overlay. Both draws share this shader.
uniform bool exposed_metal = false;
varying vec3 world_p;
float h(vec3 p) { p=fract(p*vec3(.1031,.11369,.13787)); p+=dot(p,p.yxz+19.13); return fract((p.x+p.y)*p.z); }
float g(vec3 p) {
 vec3 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),
            mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z);
}
void vertex(){world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
 vec3 c=max(COLOR.rgb,vec3(.002));
 float footprint=max(length(dFdx(world_p)),length(dFdy(world_p)));
 float resolved=1.0-smoothstep(.003,.022,footprint);
 float grain=(g(world_p*55.0+vec3(6.3,4.1,7.7))-.5)*resolved;
 float oxide=smoothstep(.04,.22,(c.r-c.b)/max(.05,c.r+c.g+c.b));
 METALLIC=exposed_metal ? mix(.73,.13,oxide):.025;
 ROUGHNESS=clamp((exposed_metal?mix(.43,.80,oxide):.62)+grain*.13,.30,.91);
 SPECULAR=exposed_metal?.48:.33;
 ALBEDO=c*(.78+.042*grain);
}