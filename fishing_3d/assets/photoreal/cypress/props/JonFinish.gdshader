// renderer: forward_plus
// Jon-specific PBR finish: existing CC0 photographic steel scan is a wear
// proxy; neutral alloy reflectance is authored, not falsely called Al scan.
shader_type spatial;
global uniform vec3 day_light;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D albedo_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_scan : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_scan : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform int finish_kind=0; // alloy, dark hardware, painted seat, cowling, rubber
varying vec3 world_at;
varying vec3 local_at;
varying vec3 world_n;
void vertex(){
    local_at=VERTEX;
    world_at=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    world_n=normalize(mat3(MODEL_MATRIX)*NORMAL);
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
        // Side-only masks: the plank floor and hull underside never take the
        // outside algae band, scrape lines or wet film.
        float under=1.-smoothstep(-.72,-.28,world_n.y);
        under*=1.-smoothstep(.38,.50,abs(local_at.x));
        float side=clamp(smoothstep(.40,.50,abs(local_at.x))*smoothstep(-.30,-.22,local_at.y),0.,1.);
        // Inner hull faces point toward the boat centre; keep them matte and
        // neutral so the night lake does not turn the cabin into brown boards.
        float bfh=abs(local_at.y+.17);
        float floor_in=(1.-smoothstep(.045,.095,bfh))*(1.-smoothstep(.55,.68,abs(local_at.x)))*(1.-smoothstep(1.86,2.12,abs(local_at.z-.06)));
        float inward=dot(normalize(world_n.xz+vec2(1e-5)),-normalize(local_at.xz+vec2(1e-5)));
        float inside=smoothstep(.05,.35,inward)*(1.-under)*(1.-floor_in);
        // The lake's own marks stay outside: on the inner faces the algae line
        // read as water standing in the boat.
        side*=1.-inside;
        // Hull bottom sits just above world water (node y .21, sole local y
        // -.176): the waterline band must use this local hull datum, not
        // world_at.y, or it falls below the mesh and vanishes.
        float wl=-.176;
        float band_top=wl+.100+.024*(.5+.5*sin(local_at.z*3.1+local_at.x*4.3));
        band_top+=.020*sin(local_at.z*9.7-local_at.x*7.3);
        float torn=sin(local_at.z*8.7+local_at.x*5.9)+.55*sin(local_at.z*2.3+local_at.x*11.1);
        float tide=smoothstep(wl-.005,wl+.005,local_at.y)*(1.-smoothstep(band_top-.006,band_top+.006,local_at.y+torn*.004));
        float algae=tide*mix(.62,1.0,smoothstep(-.45,.55,torn))*side;
        float wash=smoothstep(wl+.020,wl+.030,local_at.y)*(1.-smoothstep(band_top,band_top+.15,local_at.y+torn*.006))*side;
        bare=mix(bare,bare*vec3(.46,.56,.34),algae*.95);
        bare*=mix(vec3(1.),vec3(.76,.78,.72),1.-smoothstep(-.07,-.005,world_at.y));
        // 12-20 individually placed scrape marks: random centre, +-25 degree
        // angle, 4-40 cm long, 1.4-3.2 mm wide, both ends fading out.
        float scratch=0.0;
        for (int si=0;si<18;si++){
            float fi=float(si);
            float h1=fract(sin(fi*12.9898+1.3)*43758.5453);
            float h2=fract(sin(fi*78.233+4.1)*43758.5453);
            float h3=fract(sin(fi*37.719+7.7)*43758.5453);
            float h4=fract(sin(fi*93.989+2.9)*43758.5453);
            float h5=fract(sin(fi*45.164+5.1)*43758.5453);
            vec2 q=vec2(local_at.z-mix(-1.85,1.75,h1),local_at.y-mix(-.07,.12,h2));
            float ang=(h3-.5)*.8726646;
            vec2 dir=vec2(cos(ang),sin(ang));
            float pa=dot(q,dir);
            float pc=dot(q,vec2(-dir.y,dir.x));
            float len=mix(.04,.40,h4);
            float wid=mix(.0007,.0016,h5);
            float ends=1.-smoothstep(len*.28,len*.50,abs(pa));
            float body=1.-smoothstep(wid*.30,wid,abs(pc));
            scratch=max(scratch,body*ends);
        }
        scratch*=side;
        // Dried silt and lake mud splash just above the tide mark.
        float mud=smoothstep(.02,.07,world_at.y)*(1.-smoothstep(.09,.20,world_at.y));
        mud*=smoothstep(.30,.78,sin(world_at.x*6.3+world_at.z*8.1)*.5+.5)*side;
        bare=mix(bare,vec3(.095,.076,.048),mud*.58);
        // Inner floor: grey-brown damp silt and pooled water, never green.
        float silt=floor_in*(.58+.42*smoothstep(.20,.70,sin(local_at.x*17.+local_at.z*7.)*sin(local_at.z*9.-local_at.x*4.)*.5+.5));
        float rim=floor_in*(1.-smoothstep(.04,.16,min(.62-abs(local_at.x),1.94-abs(local_at.z-.06))));
        float puddle=floor_in*smoothstep(.42,.70,sin(local_at.x*11.+local_at.z*5.2+1.1)*sin(local_at.z*7.3-local_at.x*3.1)*.5+.5);
        silt=max(silt,rim*.95);
        bare=mix(bare,vec3(.084,.076,.066)*(.78+.35*grey(src)),silt*.90);
        bare=mix(bare,vec3(.063,.058,.052),max(rim*.55,puddle*.62));
        // Underside stays the r16 matte aluminium; sides keep band, scratches
        // and wet darkening. The inner floor is grey-brown dirt and puddle.
        vec3 lit=bare*mix(vec3(1.),vec3(.70,.72,.66),wet*.55);
        lit=mix(lit,bare*vec3(.62,.76,.40),algae*.95);
        lit=mix(lit,lit*vec3(.86,.84,.78),wash*.24);
        lit=mix(lit,vec3(.56,.59,.58),scratch*.88);
        vec3 floor_col=mix(vec3(.102,.093,.082),vec3(.078,.072,.066),clamp(max(rim*.7,puddle),0.,1.))*(.76+.34*grey(src));
        lit=mix(lit,floor_col,floor_in);
        lit=mix(lit,bare,under);
        // Inside: bare grey sheet gone dull, rain runs from the gunwale, boot
        // scuffs and dried mud low down where feet and tackle knock it.
        float run=grey(texture(wear_scan,vec2((local_at.z+local_at.x)*1.7,local_at.y*.35)).rgb);
        float cloud=grey(texture(albedo_scan,vec2(local_at.z,local_at.y+local_at.x)*.9).rgb);
        vec3 cabin=vec3(.112,.115,.108)*mix(.62,1.28,smoothstep(.25,.75,.55*run+.45*cloud));
        float boots=1.-smoothstep(-.12,.10,local_at.y+.10*(cloud-.5));
        cabin=mix(cabin,vec3(.086,.072,.052),boots*.72);
        lit=mix(lit,cabin,inside*.82);
        ALBEDO=lit;
        float rough=clamp(mix(.51,.40,hull_wear)+.10*oxide+.16*algae-.06*wet,.38,.78);
        rough=mix(rough,.94,silt*.95);
        rough=mix(rough,.86,puddle*.75);
        rough=mix(rough,.56+.06*oxide,under);
        ROUGHNESS=rough;
        METALLIC=clamp(.68*(1.-oxide*.5)*(1.-algae*.72),.12,.86);
        METALLIC=mix(METALLIC,.0,silt*.98);
        SPECULAR=mix(.42,.025,silt*.96);
        METALLIC=mix(METALLIC,.03,inside);
        ROUGHNESS=mix(ROUGHNESS,.86,inside);
        SPECULAR=mix(SPECULAR,.12,inside);
        // At night the alloy's mirror reflection shows the dock planks inside
        // the open hull as brown boards; keep the whole hull matte grey then.
        float night=1.-smoothstep(.25,.75,dot(day_light,vec3(.333)));
        METALLIC*=1.-night;
        ROUGHNESS=mix(ROUGHNESS,1.,night);
        SPECULAR*=1.-night;
        // Warm lamps tint the matte inner sides brown at night; give the
        // cabin a cool grey fill so it reads as aluminium, not brown boards.
        if (inside>0.0) {
            ALBEDO=mix(ALBEDO,vec3(.035,.037,.040),inside*night*.65);
            EMISSION=bare*vec3(.62,.78,1.0)*inside*night*.55;
        }
        NORMAL_MAP=detail;
        NORMAL_MAP_DEPTH=mix(.42,.34,silt*.8);
        AO=mix(.72,1.,arm.r);
    }else if(finish_kind==1){
        ALBEDO=mix(vec3(.20,.21,.22),vec3(.37,.38,.39),arm.r)*mix(.92,1.0,abrasion);
        METALLIC=.76; ROUGHNESS=clamp(.43+.37*arm.g-.10*wet,.42,.83);
        SPECULAR=.29; NORMAL_MAP=detail;NORMAL_MAP_DEPTH=.31;AO=mix(.64,1.,arm.r);
    }else if(finish_kind==2){
        // Muted scuffed gray-green seat paint. Chips expose underlying alloy.
        float chips=abrasion*.55;
        // Sat on for years: the paint is chalky, rubbed through in the middle
        // and dirty along the edges.
        float sat=smoothstep(.30,.62,grey(texture(wear_scan,local_at.xz*vec2(1.1,3.1)).rgb)+.25*(1.-abs(local_at.x)*2.)-.08);
        ALBEDO=mix(vec3(.20,.245,.20)*(.66+.62*grey(src)),vec3(.33,.345,.33),max(chips,sat*.45));
        ALBEDO*=mix(1.,.62,smoothstep(.34,.56,abs(local_at.x)));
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
