// renderer: forward_plus
shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
// Real gathered, solid-section woven hammocks; a filtered weave adds crossed
// thread relief, not a transparent plane imitating the silhouette.
uniform bool cord=false;
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float wr(vec2 p){return sin(6.283185*p.x)*cos(6.283185*p.y);}
void fragment(){
    if((CAMERA_VISIBLE_LAYERS & 4u)==0u && wp.y<-.02) discard;
    vec2 g=UV*(cord?vec2(34.,55.):vec2(120.,76.));
    float visible=1.-smoothstep(.13,.60,max(fwidth(g.x),fwidth(g.y)));
    float interlace=wr(g)*visible;
    float phase=fract(UV.x*4.);
    vec3 red=vec3(.29,.073,.040),gold=vec3(.42,.25,.081),blue=vec3(.040,.123,.16);
    float edge=max(.012,min(.12,fwidth(UV.x*4.)));
    vec3 body=mix(red,blue,smoothstep(.30-edge,.30+edge,phase));
    body=mix(body,gold,smoothstep(.65-edge,.65+edge,phase));
    if(cord)body=vec3(.34,.24,.13)*(.93+.06*cos(UV.y*31.));
    ALBEDO=body*(.94+.08*interlace);
    NORMAL_MAP=normalize(vec3(.08*sin(g.y*6.283185)*visible,.09*sin(g.x*6.283185)*visible,1.))*.5+.5;
    NORMAL_MAP_DEPTH=.83; ROUGHNESS=.83+.033*interlace;AO=.94+.045*interlace;SPECULAR=.21;
}
