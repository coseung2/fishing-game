shader_type spatial;
render_mode cull_disabled,unshaded;
uniform sampler2D foliage : source_color,filter_linear_mipmap,repeat_disable;
uniform vec3 tint = vec3(.76,.86,.89);
#include "res://maps/Wind.gdshaderinc"
varying float k;
void vertex(){vec3 p=MODEL_MATRIX[3].xyz;k=0.72+0.21*sin(p.x*29.+p.z);VERTEX.x+=sin(TIME*1.1+p.z*.4+VERTEX.y*3.)*.006*VERTEX.y;
	if(gust>0.){vec2 push=wind_push(p,TIME,1.)*VERTEX.y*VERTEX.y*.28;VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(push.x,0.,push.y);}}
void fragment(){vec4 tex=texture(foliage,UV);if(tex.a<.48)discard;ALBEDO=tex.rgb*tint*k*(1.-.41*UV.y)+vec3(.021,.044,.05);}
