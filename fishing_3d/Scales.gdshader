shader_type spatial;
render_mode cull_disabled;
uniform sampler2D skin_tex:source_color,filter_linear_mipmap,repeat_disable;
uniform float rate=5.;
uniform float beat=.085;
void vertex(){float tail=pow(1.-UV.x,2.);float fin=smoothstep(.32,.49,abs(UV.y-.5));VERTEX.z+=beat*(tail*sin(TIME*rate+UV.x*7.)+.19*fin*sin(TIME*rate*1.5));VERTEX.y+=beat*.16*tail*cos(TIME*rate);}
void fragment(){vec4 c=texture(skin_tex,UV);if(c.a<.28)discard;vec3 n=normalize(NORMAL);if(dot(n,VIEW)<0.)n=-n;NORMAL=n;float glint=pow(max(0.,dot(n,normalize(vec3(.18,.32,.94)))),22.);ALBEDO=c.rgb*.65;ROUGHNESS=.27;SPECULAR=.62;EMISSION=c.rgb*.47+vec3(.13,.16,.17)*glint;}
