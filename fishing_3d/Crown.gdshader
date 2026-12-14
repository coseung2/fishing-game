shader_type spatial;
render_mode cull_disabled,unshaded;
uniform sampler2D foliage : source_color,filter_linear_mipmap,repeat_disable;
varying float k;
void vertex(){vec3 p=MODEL_MATRIX[3].xyz;k=0.72+0.21*sin(p.x*29.+p.z);VERTEX.x+=sin(TIME*1.1+p.z*.4+VERTEX.y*3.)*.006*VERTEX.y;}
void fragment(){vec4 tex=texture(foliage,UV);if(tex.a<.48)discard;ALBEDO=tex.rgb*vec3(.76,.86,.89)*k*(1.-.41*UV.y)+vec3(.021,.044,.05);}
