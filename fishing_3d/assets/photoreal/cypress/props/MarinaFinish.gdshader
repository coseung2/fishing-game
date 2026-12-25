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
        // Board direction in world xz comes from the UV.y width gradient, so
        // nails sit as round 8 mm heads on both width and length axes.
        vec2 gw=dFdx(world_at.xz)*dFdx(UV.y)+dFdy(world_at.xz)*dFdy(UV.y);
        vec2 wd=normalize(gw+vec2(1e-5));
        vec2 ad=vec2(-wd.y,wd.x);
        float along=dot(world_at.xz,ad);
        float dv=abs(fract(along/.90+.5)-.5)*.90;
        float nail=1.-smoothstep(.0032,.0048,sqrt(du*du+dv*dv));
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
        // Irregular dirt runs only under the eave, under the two front window
        // sills and at clapboard lower edges; jittered noise anchors, never
        // ruled columns. About 25-35 eave/sill places around the shop.
        float warped=along+.11*sin(along*1.7+wh*1.1)+.05*sin(along*3.3-wh*.7);
        float ec=floor(warped*2.25);
        float eh=mhash(vec2(ec,3.7));
        float ep=mhash(vec2(ec,8.1))*.65+.18;
        float cdist=abs(fract(warped*2.25)-ep)/2.25;
        float ewidth=.020+.045*mhash(vec2(ec,11.3));
        float elen=.50+.90*mhash(vec2(ec,17.9));
        // Start 22 cm below the eave trim so the run clears the roof overhang.
        float etop=top-.22;
        float et=clamp(etop/max(elen,.1),0.,1.);
        float erun=step(.22,eh)*(1.-smoothstep(ewidth*.20,ewidth,cdist))*(1.-smoothstep(.66,1.,et))*(1.-.45*et)*smoothstep(-.006,.02,etop);
        float xw=world_at.x;
        float inwin=(step(7.95,xw)*(1.-step(9.45,xw))+step(12.55,xw)*(1.-step(14.05,xw)))*(1.-step(42.2,world_at.z))*step(40.8,world_at.z);
        float wt=wh-.845;
        float wco=xw*3.1+warped*.35;
        float wc=floor(wco);
        float wj=mhash(vec2(wc,5.2))*.65+.18;
        float wdist=abs(fract(wco)-wj)/3.1;
        float wwidth=.022+.042*mhash(vec2(wc,9.6));
        float wlen=.28+.55*mhash(vec2(wc,14.2));
        float wrun=inwin*step(.34,mhash(vec2(wc,2.9)))*(1.-smoothstep(wwidth*.25,wwidth,wdist))*(1.-smoothstep(.60,1.,clamp(wt/max(wlen,.08),0.,1.)))*smoothstep(-.004,.015,wt);
        float run_mask=max(erun,wrun);
        float streak_tone=mix(.78,1.12,btone*.5+.5);
        base*=1.-.22*run_mask*streak_tone;
        base=mix(base,base*vec3(.32,.27,.20),run_mask*.95);
        // Silt and runoff gathered along the bottom edge of each clapboard.
        float rwh=fract(wh/.1765);
        float bsel=smoothstep(.05,.55,btone);
        float edge_dirt=(1.-smoothstep(.010,.110,rwh*.1765))*bsel*step(.003,rwh);
        base=mix(base,base*vec3(.44,.39,.32),edge_dirt*.88);
        // Rusted eave nails: small round heads with short irregular runs.
        float nc=floor(warped*2.15);
        float nj=.18+.64*mhash(vec2(nc,7.7));
        float ndist=abs(fract(warped*2.15)-nj)/2.15;
        float ny=top-(.24+.16*mhash(vec2(nc,13.1)));
        float ndot=1.-smoothstep(.006,.009,length(vec2(ndist,ny)));
        float nlen=.06+.26*mhash(vec2(nc,19.4));
        float nsel=step(.42,mhash(vec2(nc,23.3)));
        float nrun=nsel*(1.-smoothstep(.001,.006+.014*mhash(vec2(nc,27.1)),ndist))*smoothstep(-.004,.008,ny)*(1.-smoothstep(.35,1.,clamp(ny/max(nlen,.02),0.,1.)));
        float rust=max(ndot*step(.42,mhash(vec2(nc,23.3))),nrun*.85);
        base=mix(base,vec3(.36,.17,.07)*(.78+.35*lum),rust*.94);
        // Lower 40 cm: torn moss/algae film, thicker in patches.
        float moss_low=1.-smoothstep(.32,.44,wh);
        float moss_patch=smoothstep(.30,.62,mnoise(vec2(along*2.6+4.1,wh*3.4)));
        float moss_low_f=moss_low*moss_patch;
        base=mix(base,base*vec3(.46,.55,.33),moss_low_f*.86);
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
    vec3 emis=paint.rgb*ember*(.89+.11*arm.r);
    if (CAMERA_POSITION_WORLD.y<0.0) {
        float night=1.0-smoothstep(.25,.75,dot(day_light,vec3(.333)));
        emis+=base*vec3(.95,1.10,1.25)*night*mix(.72,1.05,wicks)*(1.-.22*shelter_under);
    }
    METALLIC=metal*(.61+.39*arm.b);
    SPECULAR=.23+.18*metal;
    EMISSION=emis;
}
