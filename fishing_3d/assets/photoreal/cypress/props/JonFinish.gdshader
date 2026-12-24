// renderer: forward_plus
// Jon-specific PBR finish: existing CC0 photographic steel scan is a wear
// proxy; neutral alloy reflectance is authored, not falsely called Al scan.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D albedo_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_scan : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_scan : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform int finish_kind=0; // alloy, dark hardware, painted seat, cowling, rubber
varying vec3 world_at;
varying vec3 local_at;
void vertex(){
    local_at=VERTEX;
    world_at=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
float grey(vec3 c){return dot(c,vec3(.2126,.7152,.0722));}
void fragment(){
    vec2 uv=UV*1.25;
    vec3 src=texture(albedo_scan,uv).rgb;
    vec3 arm=texture(arm_scan,uv).rgb;
    vec3 detail=texture(normal_scan,uv).rgb;
    float w=grey(texture(wear_scan,UV*vec2(.78,6.4)).rgb);
    // High-pass the stretched photographic wear so it becomes directional
    // abrasion, not repeating wide paint stripes. The hull skin's U runs
    // lengthwise; the scratch scale is metre-defined by the UVs.
    float low=grey(texture(wear_scan,UV*vec2(.78,6.4)+vec2(0.0,.015)).rgb);
    float abrasion=smoothstep(.016,.074,w-low);
    float oxide=smoothstep(.09,.42,(1.0-arm.r)*.78+.18*(1.0-grey(src)));
    // Float lives at Local's y=.21. The actual lake datum y=0 is used for
    // freshly wetted metal; irregular old tide stain follows the hull.
    float edge=.052+.025*arm.r+.011*sin(local_at.z*5.7+local_at.x*4.1);
    float wet=1.0-smoothstep(-.025,edge,world_at.y);
    float oldline=(1.0-smoothstep(-.09,-.045,local_at.y))*(.18+.60*oxide);
    if(finish_kind==0){
        vec3 bare=mix(vec3(.52,.55,.57),vec3(.77,.79,.80),clamp(.53+grey(src)*.73,0.0,1.0));
        bare*=mix(1.04,.86,oxide);
        bare=mix(bare,vec3(.82,.84,.85),abrasion*.32);
        ALBEDO=bare*mix(vec3(1.),vec3(.67,.69,.64),max(wet*.59,oldline*.43));
        ROUGHNESS=clamp(.38+.32*arm.g+.14*oxide-.11*abrasion-.13*wet,.32,.72);
        METALLIC=clamp(.93-.18*oxide-.12*oldline,.66,.97);
        SPECULAR=.38;
        NORMAL_MAP=detail;
        NORMAL_MAP_DEPTH=.38;
        AO=mix(.67,1.,arm.r);
    }else if(finish_kind==1){
        ALBEDO=mix(vec3(.20,.21,.22),vec3(.37,.38,.39),arm.r)*mix(.92,1.0,abrasion);
        METALLIC=.76; ROUGHNESS=clamp(.43+.37*arm.g-.10*wet,.42,.83);
        SPECULAR=.29; NORMAL_MAP=detail;NORMAL_MAP_DEPTH=.31;AO=mix(.64,1.,arm.r);
    }else if(finish_kind==2){
        // Muted scuffed gray-green seat paint. Chips expose underlying alloy.
        float chips=abrasion*.55;
        ALBEDO=mix(vec3(.22,.28,.24)*(.80+.45*grey(src)),vec3(.52,.55,.56),chips);
        METALLIC=.13+.57*chips; ROUGHNESS=clamp(.57+.24*arm.g,.58,.86);
        SPECULAR=.16;NORMAL_MAP=detail;NORMAL_MAP_DEPTH=.24;AO=mix(.68,1.,arm.r);
    }else if(finish_kind==3){
        ALBEDO=mix(vec3(.043,.049,.052),vec3(.095,.104,.110),abrasion*.64+arm.r*.22);
        METALLIC=.05;ROUGHNESS=clamp(.42+.31*arm.g+.12*abrasion,.48,.80);
        SPECULAR=.20;NORMAL_MAP=detail;NORMAL_MAP_DEPTH=.22;AO=mix(.62,1.,arm.r);
    }else{
        ALBEDO=vec3(.028,.032,.034)*(.73+.38*arm.r);
        METALLIC=0.;ROUGHNESS=.78+.15*arm.g;SPECULAR=.075;
        NORMAL_MAP=detail;NORMAL_MAP_DEPTH=.17;AO=mix(.61,1.,arm.r);
    }
}
