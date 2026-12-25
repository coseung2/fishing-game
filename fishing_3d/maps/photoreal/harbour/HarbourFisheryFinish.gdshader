shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Vertex color is already half-linear brightness (reference: integrated #326).
// Original world-salted PBR finish, no image textures, no screen/normal texture reads.
global uniform vec3 day_light;
uniform int material_role = 0; // 0 concrete wall / 1 finish / 2 metal / 3 lit room and tubes
varying vec3 wp;
varying vec3 wn;
float h3(vec3 p) {
    p = fract(p * vec3(.1031,.1030,.0973));
    p += dot(p,p.yxz+33.33);
    return fract((p.x+p.y)*p.z);
}
float val(vec3 p) {
    vec3 q=floor(p), f=fract(p); f=f*f*(3.-2.*f);
    return mix(mix(mix(h3(q),h3(q+vec3(1,0,0)),f.x),
                   mix(h3(q+vec3(0,1,0)),h3(q+vec3(1,1,0)),f.x),f.y),
               mix(mix(h3(q+vec3(0,0,1)),h3(q+vec3(1,0,1)),f.x),
                   mix(h3(q+vec3(0,1,1)),h3(q+vec3(1,1,1)),f.x),f.y),f.z);
}
void vertex(){
    wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
    vec3 n=normalize(wn);
    float fp=max(length(dFdx(wp)),length(dFdy(wp)));
    float detail=1.-smoothstep(.007,.060,fp);
    float broad=val(wp*.72+vec3(4.8,9.2,1.7));
    float drip=val(wp*vec3(5.8,.28,5.8)+vec3(2.,11.,5.));
    float fine=val(wp*35.+vec3(1.,.6,13.));
    float vertical=1.-abs(n.y);
    // Uneven chloride staining/moss; darker than the old washed-out shell.
    float wet=smoothstep(.49,.84,drip*.76+broad*.24)*vertical*(material_role==0?.72:.31);
    float salt=smoothstep(.62,.91,drip+broad*.10)*vertical*.27;
    float night=1.-smoothstep(.20,.72,dot(day_light,vec3(.333333)));
    vec3 base=max(COLOR.rgb,vec3(.006))*(.88+.17*broad+(fine-.5)*.07*detail);
    vec3 stain=base*vec3(.58,.69,.57);
    ALBEDO=mix(mix(base,stain,wet),base*vec3(.82,.84,.75),salt);
    // Night lamp bounce keeps the new pale concrete from reading cold blue.
    ALBEDO*=mix(vec3(1.),vec3(1.22,.93,.68),night*.90);
    float metal=material_role==2?.30:(material_role==1?.055:0.);
    METALLIC=metal*(.77+.21*broad);
    ROUGHNESS=clamp((material_role==2?.60:.83)+(fine-.5)*.08*detail+(drip-.5)*.20,.43,.97);
    SPECULAR=.35+metal*.32;
    float gx=val((wp+vec3(.008,0,0))*35.+vec3(1.,.6,13.))-fine;
    float gy=val((wp+vec3(0,.008,0))*35.+vec3(1.,.6,13.))-fine;
    float gz=val((wp+vec3(0,0,.008))*35.+vec3(1.,.6,13.))-fine;
    vec3 grad=vec3(gx,gy,gz);
    NORMAL=normalize((VIEW_MATRIX*vec4(normalize(n-(grad-n*dot(n,grad))*.15*detail),0.)).xyz);
    if(material_role==3){
        // Real backing geometry behind glazing; warm and dim so it reads as
        // a lit room behind glass instead of a flat white glowing plate.
        EMISSION=vec3(.66,.35,.12)*(.035+night*.62);
        ROUGHNESS=.69;
    }
}
