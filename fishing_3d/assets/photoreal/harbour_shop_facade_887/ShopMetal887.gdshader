shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
// Authored linear pigments identify bare galvanized metal, oxide, enamel and cloth.
uniform int finish_kind : hint_range(0,2)=0;
varying vec3 p;
void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float hash3(vec3 a){a=fract(a*.1031);a+=dot(a,a.yzx+19.19);return fract((a.x+a.y)*a.z);}
float grain(vec3 a){vec3 i=floor(a),f=fract(a);f=f*f*(3.-2.*f);return mix(mix(mix(hash3(i),hash3(i+vec3(1,0,0)),f.x),mix(hash3(i+vec3(0,1,0)),hash3(i+vec3(1,1,0)),f.x),f.y),mix(mix(hash3(i+vec3(0,0,1)),hash3(i+vec3(1,0,1)),f.x),mix(hash3(i+vec3(0,1,1)),hash3(i+vec3(1,1,1)),f.x),f.y),f.z);}
void fragment(){
 vec3 c=max(COLOR.rgb,vec3(.002));
 float fp=max(length(dFdx(p)),length(dFdy(p)));
 float mask=1.-smoothstep(.002,.024,fp);
 float speck=(grain(p*vec3(68.,72.,63.))-.5)*mask;
 float rust=smoothstep(.05,.24,(c.r-c.b)/max(.06,c.r+c.g+c.b));
 float textile=finish_kind==2 ? 1.:0.;
 ALBEDO=c*(.84+speck*.06);
 ROUGHNESS=clamp((finish_kind==0?mix(.38,.79,rust):mix(.61,.91,textile))+speck*.14,.31,.98);
 METALLIC=finish_kind==0?mix(.70,.10,rust):.025;
 SPECULAR=mix(.38,.25,textile);
}
