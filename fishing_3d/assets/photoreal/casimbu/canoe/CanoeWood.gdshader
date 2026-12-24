// renderer: forward_plus
// Casimbu-only scanned timber, hand-cut log geometry and water-contact finish.
shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 trim : source_color = vec4(.50,.20,.13,1.0);
uniform int part_kind=0; // outer, inner, rim, thwart, paddle, stake, eye
uniform bool beached=false;
varying vec3 world_at;
varying vec3 local_at;
void vertex(){local_at=VERTEX;world_at=(MODEL_MATRIX*vec4(VERTEX,1)).xyz;}
void fragment(){
    // Local boat material only: the mirrored camera sits below datum. Keep
    // the dry hull and its proper reflection, never a submerged dark blocker.
    if(CAMERA_POSITION_WORLD.y<-.015 && world_at.y<-.001)discard;
    // Metric UV: V follows the individual log/beam/paddle length. Grain in
    // the existing rough_wood photo is longitudinal; no world-triplanar
    // seams across the carved gunwale or false stone-like print.
    vec2 uv=UV*vec2(1.4,.80);
    vec3 scan=texture(grain,uv).rgb;
    vec3 data=texture(arm,uv).rgb;
    float light=dot(scan,vec3(.2126,.7152,.0722));
    float edge=abs(local_at.z)/2.60;
    float sheer=.27+.12*pow(edge,3.)+.012*pow(max(0.,-local_at.z/2.6),2.);
    // Broken former paint stripe on the upper outer sheer only, from
    // actual scan pore modulation; real exposed wood stays visible.
    float weather=clamp(.40+.5*data.r-.7*light,0.,.75);
    float coat=smoothstep(sheer-.058,sheer-.015,local_at.y)*(1.-weather);
    float wet_edge=.052+.025*(1.-data.r)+.013*sin(local_at.z*4.7+data.r*5.0);
    float wet=1.-smoothstep(-.028,wet_edge,world_at.y);
    float oldline=(1.-smoothstep(-.075,-.012,local_at.y))*(.18+.30*(1.-data.r));
    vec3 bare=scan*vec3(.88,.79,.70);
    if(part_kind==0){
        vec3 worn_trim=trim.rgb*clamp(.64+.93*sqrt(max(light,0.)),.66,1.08);
        bare=mix(bare,worn_trim,coat*.64);
        ALBEDO=bare*mix(vec3(1.),vec3(.57,.60,.58),max(wet,oldline));
        ROUGHNESS=mix(clamp(.50+.36*data.g,.62,.94),.43+.10*data.g,wet);
        SPECULAR=mix(.085,.20,wet);
        NORMAL_MAP_DEPTH=mix(.68,.49,wet);
        // Casimbu main river is physically at y=0, no swell displacement.
        // World position follows actual moving hull, never its local datum.
        if(!beached){
            float y=world_at.y;
            float film_top=clamp(.044+.009*(1.-2.*data.r)+.007*sin(local_at.z*4.7+data.r*5.),.030,.060);
            float film=1.-smoothstep(.006,film_top,y);
            // Slight edge contrast only on the hull below the real intersection.
            float meniscus=(1.-smoothstep(.004,.024,-y))*step(y,0.);
            float submerged=(1.-smoothstep(-.042,-.005,y));
            float bio=submerged*smoothstep(.40,.72,data.r*.55+(1.-light)*.45);
            vec3 damp=bare*mix(vec3(1.),vec3(.54,.58,.55),film);
            damp*=mix(vec3(1.),vec3(.80,.87,.73),bio*.32);
            damp*=mix(vec3(1.),vec3(.88,.91,.89),meniscus*.66);
            ALBEDO=damp;
            ROUGHNESS=mix(clamp(.50+.36*data.g,.62,.94),.42+.10*data.g,film);
            ROUGHNESS=mix(ROUGHNESS,.35+.10*data.g,meniscus*.42);
            SPECULAR=mix(.085,.22,film);
            SPECULAR=mix(SPECULAR,.26,meniscus*.40);
            NORMAL_MAP_DEPTH=mix(.68,.46,film);
        }
    } else if(part_kind==6){
        ALBEDO=scan*vec3(.66,.68,.63);
        ROUGHNESS=clamp(.42+.46*data.g,.56,.95);
        SPECULAR=.22;METALLIC=.51;
        NORMAL_MAP_DEPTH=.38;
    } else {
        vec3 factor=part_kind==1 ? vec3(1.03,.91,.80) : (part_kind==2 ? vec3(1.08,.98,.85) : vec3(.95,.88,.78));
        ALBEDO=scan*factor*mix(1.,.78,wet*.46);
        ROUGHNESS=clamp(.57+.31*data.g,.64,.95);
        SPECULAR=.082;NORMAL_MAP_DEPTH=.62;
    }
    // Beached hull keeps historic water staining below but receives no
    // arbitrary blanket darkening; live height remains the only wet gate.
    AO=mix(.60,1.,data.r);
    NORMAL_MAP=texture(grain_normal,uv).rgb;
    if(part_kind!=6)METALLIC=0.;
}
