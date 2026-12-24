// renderer: forward_plus
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
global uniform vec3 day_light;
uniform sampler2D albedo_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_scan : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_scan : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 paint : source_color = vec4(1.0);
uniform float coverage : hint_range(0,1) = 0.0;
uniform float relief : hint_range(0,1.5) = 0.6;
uniform float rough_floor : hint_range(0,1) = 0.4;
uniform float metal : hint_range(0,1) = 0.0;
uniform float wicks : hint_range(0,1) = 0.0;
uniform float ember : hint_range(0,4) = 0.0;
uniform vec2 repeat_m = vec2(0.85);
uniform float planks : hint_range(0,0.35) = 0.0;
uniform float stains : hint_range(0,1) = 0.0;
uniform float shelter = 0.0;
uniform float floor_y = 1.4;
varying vec3 world_at;
void vertex() { world_at = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment() {
    vec2 uv = UV * repeat_m;
    vec3 bare = texture(albedo_scan,uv).rgb;
    vec3 arm = texture(arm_scan,uv).rgb;
    if (planks>0.05) {
        // The scan's own plank seams stretch into long dark bars on this deck;
        // use a clean weathered wood tone with fine grain and per-board variation.
        float grain=sin(world_at.x*31.+world_at.z*7.)*.5+sin(world_at.z*13.-world_at.x*19.)*.5;
        bare=vec3(.405,.335,.262)*(1.+.075*grain);
        arm=vec3(.88,.68,.55);
    }
    float lum = dot(bare,vec3(.2126,.7152,.0722));
    float rubbed = clamp((arm.g-.54)*.36 + (1.-arm.r)*.28,0.,.30);
    vec3 coated = paint.rgb * (.68+.64*sqrt(max(lum,0.)));
    vec3 base = mix(bare,coated,coverage*(1.-rubbed));
    // The scan has a few pitch-black knots; keep them as shadowed grain, not holes.
    float grey_lum=dot(base,vec3(.2126,.7152,.0722));
    float hole=smoothstep(.11,.025,grey_lum);
    base = mix(base,vec3(grey_lum+.12)*vec3(1.05,.92,.76),hole*.90);
    base = max(base, vec3(.115,.100,.083));
    if (planks>0.05) {
        // On deck/plank faces keep scan seams soft instead of reading as black bars.
        vec3 flatc=vec3(dot(base,vec3(.3,.59,.11)))*vec3(1.06,.93,.80);
        base=mix(base,flatc,clamp(planks*2.6,0.,.72));
        base=max(base,vec3(.150,.130,.105));
    }
    // Boards are cut from different planks of the same weathered scan.
    float row = mod(floor(UV.y*13.0+.001),13.0);
    float own = fract(sin((row+1.37)*12.9898)*43758.5453);
    base *= 1.+planks*(own*2.-1.);
    // Dark iron deck nails in pairs near both edges of each board.
    if (planks>0.05 && coverage<0.85) {
        float ruv = fract(UV.y*13.0+.001);
        float along = fract(world_at.z*.82+.11);
        float edge_n = step(abs(ruv-.23),.070)+step(abs(ruv-.77),.070);
        float nail = edge_n*(1.-smoothstep(.020,.058,abs(along-.5)));
        base *= mix(1.0,.30,clamp(nail,0.,1.));
    }
    // The real lake datum is y=0. A broken dark water mark climbs 20-40 cm
    // up every wet pile and post, not to dry shirts, sign or roof materials.
    float wick_level=.17+.13*arm.r+.035*sin(4.1*world_at.x+2.7*world_at.z);
    float wet = wicks*(1.-smoothstep(-.035,wick_level,world_at.y));
    float damp = 0.;
    if (stains>0.) {
        // Blotchy damp patches, never long ruled stripes across the deck.
        float a = sin(world_at.x*2.1+sin(world_at.z*1.7)*2.2)*sin(world_at.z*2.7+sin(world_at.x*1.3)*1.8);
        float b = sin(world_at.x*6.1-world_at.z*5.3+2.0)*sin(world_at.z*7.7+world_at.x*4.3);
        float n = a*.7+b*.3;
        damp = stains*smoothstep(.15,.78,n*.5+.5);
        base *= mix(1.,.93,damp);
    }
    // Painted siding picks up vertical grime and splash at its foot.
    if (coverage>0.4) {
        float streak=sin(world_at.x*3.1+sin(world_at.z*1.7)*2.0+world_at.y*.8)*sin(world_at.z*2.9+sin(world_at.x*1.3)*1.8+world_at.y*.5);
        float low=smoothstep(3.4,.15,world_at.y+.40*sin(world_at.x*2.7+world_at.z*1.9));
        float dirt=clamp(.48+.34*smoothstep(.05,.9,streak*.5+.5)+.28*low,0.,.92);
        base*=mix(vec3(1.),vec3(.56,.54,.47),dirt);
    }
    ALBEDO = base*mix(vec3(1.),vec3(.68,.72,.60),max(wet,damp*.4));
    float night = 1.0-smoothstep(.25,.75,dot(day_light,vec3(.333)));
    // Wicks mark wet piles, whose mirrored undersides would otherwise read as
    // black pillars in the night water; lift only those.
    float glow=mix(.08,1.35,wicks);
    EMISSION = base*vec3(.11,.14,.18)*night*glow;
    // Under a roof: the deck, beams and the foot of each post sit in the
    // building's own shade instead of full open-sky light.
    if (shelter>0.0) {
        float under= (1.-smoothstep(3.2,4.2,world_at.y));
        under*= smoothstep(-5.4,-4.0,world_at.x)*(1.-smoothstep(4.0,5.4,world_at.x));
        under*= smoothstep(-5.2,-3.6,world_at.z)*(1.-smoothstep(7.0,8.6,world_at.z));
        float foot= smoothstep(floor_y-.25,floor_y+.05,world_at.y)*(1.-smoothstep(floor_y+.15,floor_y+.75,world_at.y));
        ALBEDO*= mix(1.0,.34,under)*(1.0-.28*foot);
    }
    vec3 nscan=texture(normal_scan,uv).rgb;
    NORMAL_MAP=vec3(.5,.5,1.);
    NORMAL_MAP_DEPTH=0.0;
    ROUGHNESS=clamp(rough_floor+(1.-rough_floor)*arm.g,.12,.98)*(1.-.19*max(wet,damp*.5));
    AO=mix(1.,max(arm.r,.86),.84);
    METALLIC=metal*(.61+.39*arm.b);
    SPECULAR=.23+.18*metal;
    if (planks>0.05) { ROUGHNESS=1.0; SPECULAR=0.0; METALLIC=0.0; }
    EMISSION+=paint.rgb*ember*(.89+.11*arm.r);
}
