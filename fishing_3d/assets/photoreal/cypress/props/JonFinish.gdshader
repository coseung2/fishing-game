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
    float abrasion=smoothstep(.012,.060,w-low);
    float oxide=smoothstep(.09,.42,(1.0-arm.r)*.78+.18*(1.0-grey(src)));
    // Float lives at Local's y=.21. The actual lake datum y=0 is used for
    // freshly wetted metal; irregular old tide stain follows the hull.
    float edge=.052+.025*arm.r+.011*sin(local_at.z*5.7+local_at.x*4.1);
    float wet=1.0-smoothstep(-.025,edge,world_at.y);
    float oldline=(1.0-smoothstep(-.09,-.045,local_at.y))*(.18+.60*oxide);
    if(finish_kind==0){
        // Matte aluminium, near #8A8F8C in the evening light. The scanned
        // wear only modulates the neutral alloy; no green paint is claimed.
        float grain=clamp(.35+grey(src)*.75,0.,1.);
        vec3 bare=vec3(.150,.160,.154)*mix(.82,1.22,grain);
        bare*=mix(1.03,.84,oxide);
        bare=mix(bare,bare*vec3(.76,.74,.68),oxide*.55);
        // Scuffs and scratches gather at the waterline and the bow, not as
        // repeating marks over the whole hull side.
        float near_water=1.0-smoothstep(.09,.38,world_at.y);
        float bow=1.0-smoothstep(-2.05,-1.25,local_at.z);
        float hull_wear=abrasion*clamp(max(near_water,bow*.85),0.,1.);
        bare+=vec3(.085,.090,.088)*hull_wear;
        // Green-brown algae slime band hugs the waterline and hangs below it,
        // torn into ragged tongues along the hull.
        float tide=smoothstep(-.21,.015,world_at.y)*(1.-smoothstep(.03,.105,world_at.y));
        float torn=sin(world_at.x*8.7+world_at.z*5.9)+.55*sin(world_at.x*2.3+world_at.z*11.1)+.30*sin(world_at.x*21.0+world_at.z*17.0);
        float algae=tide*mix(.28,.98,smoothstep(-.45,.55,torn));
        bare=mix(bare,vec3(.070,.100,.044),algae*.82);
        // Dried silt and lake mud splash just above the tide mark.
        float mud=smoothstep(.02,.09,world_at.y)*(1.-smoothstep(.12,.30,world_at.y));
        mud*=smoothstep(.30,.78,sin(world_at.x*6.3+world_at.z*8.1)*.5+.5);
        bare=mix(bare,vec3(.095,.076,.048),mud*.58);
        // Shallow bilge water pooled on the flat inner floor (local y=-.17),
        // irregular so the ribs and bare alloy still show round its edge.
        float bfh=abs(local_at.y+.17);
        // One connected shallow pool across the inner floor, smooth edge, no
        // speckles poking through the plate.
        vec2 q=vec2(local_at.x/.37,(local_at.z-.16)/.88);
        float bilge=(1.-smoothstep(.030,.075,bfh))*smoothstep(.04,.26,1.-dot(q,q));
        vec3 pool=vec3(.024,.034,.028)*(.78+.35*grey(src));
        vec3 outc=mix(bare*mix(vec3(1.),vec3(.70,.72,.66),wet*.6),pool,bilge*.94);
        ALBEDO=outc;
        ROUGHNESS=clamp(mix(.51,.40,hull_wear)+.10*oxide+.16*algae-.06*wet,.38,.78);
        ROUGHNESS=mix(ROUGHNESS,.055,bilge*.92);
        METALLIC=clamp(.68*(1.-oxide*.5)*(1.-algae*.72),.12,.86);
        METALLIC=mix(METALLIC,.02,bilge*.95);
        SPECULAR=mix(.42,.82,bilge);
        NORMAL_MAP=detail;
        NORMAL_MAP_DEPTH=mix(.42,.06,bilge);
        AO=mix(.72,1.,arm.r);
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
