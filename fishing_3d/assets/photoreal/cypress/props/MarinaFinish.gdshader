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
uniform float weather = 0.0;
uniform float weather_base = 0.0;
uniform float weather_eave = 3.0;
varying vec3 world_at;
varying vec3 world_n;
void vertex() {
    world_at = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
    world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
void fragment() {
    vec2 uv = UV * repeat_m;
    vec3 bare = texture(albedo_scan,uv).rgb;
    vec3 arm = texture(arm_scan,uv).rgb;
    float lum = dot(bare,vec3(.2126,.7152,.0722));
    float rubbed = clamp((arm.g-.54)*.36 + (1.-arm.r)*.28,0.,.30);
    vec3 coated = paint.rgb * (.68+.64*sqrt(max(lum,0.)));
    vec3 base = mix(bare,coated,coverage*(1.-rubbed));
    // The scan has a few pitch-black knots; keep them as shadowed grain, not holes.
    base = max(base, vec3(.045,.041,.035));
    // Boards are cut from different planks of the same weathered scan.
    float row = mod(floor(UV.y*13.0+.001),13.0);
    float own = fract(sin((row+1.37)*12.9898)*43758.5453);
    base *= 1.+planks*(own*2.-1.);
    // Recessed iron nail heads in pairs near both edges of each deck board;
    // only on board tops. Width and length are separate metric axes, so each
    // head is a ~1.2 cm disc, never a strip ruled along the plank.
    if (planks>0.05 && coverage<0.85 && world_n.y>.82) {
        const float BOARD_W=.14;
        float ruv = fract(UV.y*13.0+.001);
        float du = min(abs(ruv-.23),abs(ruv-.77))*BOARD_W;
        float along = fract(world_at.z*1.10+.11);
        float dv = (along-.5)/1.10;
        float nail = 1.-smoothstep(.0046,.0062,sqrt(du*du+dv*dv));
        base *= mix(1.0,.50,nail);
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
        base *= mix(1.,.84,damp);
    }
    // Exterior bait-shop wall weather, multiplied over the scan/paint only so
    // the wood grain and plank joints stay intact: lower 60 cm of lake mud
    // with a torn top edge, and narrow rain runnels below the eave.
    if (weather>0.0 && abs(world_n.y)<.88) {
        float wh=world_at.y-weather_base;
        float along=world_at.x*.92+world_at.z*1.08;
        float rag=sin(world_at.x*9.3+world_at.z*7.1)*.045+sin(world_at.x*23.+world_at.z*17.)*.018;
        float mud=1.-smoothstep(.36+rag,.66+rag,wh);
        mud*=.74+.26*(sin(world_at.x*15.+world_at.z*11.)*.5+.5);
        base*=mix(vec3(1.),vec3(.36,.31,.23),mud*.92);
        float t=clamp((weather_eave-world_at.y)/max(weather_eave-weather_base,.1),0.,1.);
        // Sparse irregular runnels: two incommensurate spatial bands thresholded
        // into broken streaks, never a regular vertical ruling across the claps.
        float wa=sin(along*6.3+sin(world_at.y*1.35)*1.7+sin(along*2.7)*.9)*.5+.5;
        float wb=sin(along*17.9+world_at.y*2.1+sin(along*5.1)*1.3)*.5+.5;
        float line=smoothstep(.76,.94,wa)*smoothstep(.55,.84,wb);
        line*=smoothstep(-.03,.12,t)*(1.-smoothstep(.82,1.03,t));
        base*=mix(vec3(1.),vec3(.60,.59,.53),line*.74);
    }
    ALBEDO = base*mix(vec3(1.),vec3(.68,.72,.60),max(wet,damp*.4));
    // Under a roof: occlusion in the AO channel, not a flat albedo darkening.
    // Floor stays near .58 so the real eave/roof shadow shape shows; interior
    // walls sink to .45; contact at post feet goes lower still.
    float shelter_under=0.0;
    float shelter_occ=1.0;
    if (shelter>0.0) {
        float under= (1.-smoothstep(3.2,4.2,world_at.y));
        under*= smoothstep(-5.4,-4.0,world_at.x)*(1.-smoothstep(4.0,5.4,world_at.x));
        under*= smoothstep(-5.2,-3.6,world_at.z)*(1.-smoothstep(7.0,8.6,world_at.z));
        float foot= smoothstep(floor_y-.25,floor_y+.05,world_at.y)*(1.-smoothstep(floor_y+.15,floor_y+.75,world_at.y));
        shelter_under=under;
        float wall=under*(1.-smoothstep(.35,.85,abs(world_n.y)));
        shelter_occ=mix(1.0,.58,under)*(1.0-.26*wall)*(1.0-.30*foot);
    }
    NORMAL_MAP=texture(normal_scan,uv).rgb;
    NORMAL_MAP_DEPTH=relief;
    ROUGHNESS=clamp(rough_floor+(1.-rough_floor)*arm.g,.12,.98)*(1.-.19*max(wet,damp*.5));
    AO=mix(1.,arm.r,.84)*shelter_occ;
    AO_LIGHT_AFFECT=mix(0.2,0.56,shelter_under);
    // Only the water's mirrored camera sees this fill, standing in for the
    // lake's reflected light on wet undersides; real night wood emits nothing.
    if (CAMERA_POSITION_WORLD.y<0.0) {
        float night=1.0-smoothstep(.25,.75,dot(day_light,vec3(.333)));
        EMISSION+=base*vec3(.95,1.10,1.25)*night*mix(.72,1.05,wicks)*(1.-.22*shelter_under);
    }
    METALLIC=metal*(.61+.39*arm.b);
    SPECULAR=.23+.18*metal;
    EMISSION=paint.rgb*ember*(.89+.11*arm.r);
}
