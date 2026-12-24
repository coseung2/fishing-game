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
float mhash(vec2 p){ vec3 q=fract(p.xyx*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float mnoise(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); return mix(mix(mhash(i),mhash(i+vec2(1.,0.)),f.x),mix(mhash(i+vec2(0.,1.)),mhash(i+vec2(1.,1.)),f.x),f.y); }
float mfbm(vec2 p){ return mnoise(p)*.56+mnoise(p*2.17+7.3)*.29+mnoise(p*4.61-2.1)*.15; }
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
        float top=weather_eave-world_at.y;
        // Long clapboards differ in brightness by +-12%, varying smoothly
        // along the board; no block hash cells.
        float brow=floor(wh/.1765);
        float btone=mnoise(vec2(along*.33+brow*9.7,brow*4.3))*2.-1.;
        base*=1.+.12*btone;
        // Narrow vertical runnels only: 1-6 cm wide and 20-120 cm long, from
        // the eave underside and from the wet lower edge, each fading out.
        float colA=smoothstep(.60,.74,mnoise(vec2(along*31.,9.1))*.62+mnoise(vec2(along*14.,2.7))*.38);
        float lenA=.20+.90*mnoise(vec2(along*43.,5.3));
        float tA=clamp(top/max(lenA,.12),0.,1.);
        float dripA=colA*smoothstep(-.01,.035,top)*(1.-smoothstep(.55,1.0,tA))*(1.-.55*tA);
        float colB=smoothstep(.60,.74,mnoise(vec2(along*37.,21.7))*.62+mnoise(vec2(along*16.3,4.9))*.38);
        float lenB=.20+.90*mnoise(vec2(along*47.,13.1));
        float tB=clamp(wh/max(lenB,.12),0.,1.);
        float dripB=colB*smoothstep(-.004,.030,wh)*(1.-smoothstep(.55,1.0,tB))*(1.-.55*tB);
        base*=mix(vec3(1.),vec3(.64,.62,.54),dripA*.72);
        base*=mix(vec3(1.),vec3(.48,.40,.29),dripB*.78);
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
        // Interior shading grows 1.0 at the open eave edge to .30 deep
        // inside, plus a 30 cm contact ring at each post foot and wall base.
        float depth_edge=min(min(5.4-abs(world_at.x),world_at.z+5.2),8.6-world_at.z);
        float deep=mix(1.0,.30,smoothstep(.15,5.6,depth_edge));
        float pdx=abs(world_at.x)-4.3;
        float pdz=min(min(abs(world_at.z-1.2),abs(world_at.z-3.6)),abs(world_at.z-6.0));
        float post_contact=1.-smoothstep(.06,.40,length(vec2(pdx,pdz)));
        ALBEDO*=mix(1.0,deep,under);
        shelter_occ=mix(1.0,.90,under)*(1.0-.50*post_contact*under)*(1.0-.14*wall)*(1.0-.28*foot);
    }
    NORMAL_MAP=texture(normal_scan,uv).rgb;
    NORMAL_MAP_DEPTH=relief;
    ROUGHNESS=clamp(rough_floor+(1.-rough_floor)*arm.g,.12,.98)*(1.-.19*max(wet,damp*.5));
    AO=mix(1.,arm.r,.84)*shelter_occ;
    AO_LIGHT_AFFECT=mix(0.2,0.55,shelter_under);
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
