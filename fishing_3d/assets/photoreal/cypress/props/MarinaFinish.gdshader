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
        float brow=floor(wh/.1765);
        float rwh=fract(wh/.1765);
        float btone=mnoise(vec2(along*.33+brow*9.7,brow*4.3))*2.-1.;
        base*=1.+.10*btone;
        // Lower 0-55 cm: low-frequency dirt wash (20-60 cm patches) is the main
        // layer; bottom multiplies albedo ~.55, fading upward, with a fbm
        // boundary moving +-20 cm.
        float low_edge=.56+.20*(mfbm(vec2(along*1.15+2.7,wh*.7+1.9))*2.-1.);
        float low=1.-smoothstep(low_edge-.06,low_edge+.06,wh);
        float lb=mnoise(vec2(along*2.1+4.2,wh*2.6+1.1));
        vec3 low_tint=mix(vec3(.22,.18,.14),vec3(.10,.082,.064),lb);
        base=mix(base,base*low_tint,low);
        // Eave 0-90 cm: grey-brown low-frequency cloud blotches up to .62x.
        float eave_band=1.-smoothstep(.15,1.25,top);
        float n0=mnoise(vec2(along*1.55+1.3,wh*2.0+5.1))*.68+mnoise(vec2(along*.62+7.1,wh*1.1+2.3))*.32;
        float cloud=smoothstep(.22,.68,n0);
        base=mix(base,base*mix(vec3(.32,.28,.23),vec3(.15,.125,.10),cloud),eave_band*cloud);
        // <=10 irregular drips on the visible east and south faces: 3-10 cm
        // wide, 20-70 cm long, different strengths .75-.9x; jittered anchors.
        float dmask=1.;
        if (world_n.x>.55 || world_n.z<-.55) {
            float coord=world_n.x>.55 ? world_at.z : world_at.x;
            float c0=world_n.x>.55 ? 40.2 : 7.4;
            float c1=world_n.x>.55 ? 45.8 : 14.6;
            for (int di=0;di<5;di++){
                float df=float(di);
                float ha=mhash(vec2(df,4.1+floor(world_at.z*.01)));
                float hb=mhash(vec2(df,9.3));
                float hc=mhash(vec2(df,14.7));
                float hd=mhash(vec2(df,21.1));
                float anchor=c0+.04+(c1-c0-.08)*fract(ha+df*.317);
                float dx=abs(coord-anchor);
                float wid=.015+.035*hb;
                float start=.25+.22*hc;
                float len=.20+.50*hd;
                float dd=top-start;
                float m=(1.-smoothstep(wid*.2,wid,dx))*smoothstep(-.006,.015,dd)*(1.-smoothstep(.55,1.,clamp(dd/max(len,.1),0.,1.)));
                float str=.75+.15*mhash(vec2(df,29.3));
                dmask=min(dmask,mix(1.,str*.32,m));
            }
        }
        base*=dmask;
        // Board seam dirt and south-face paint fade.
        float seam=min(1.,(1.-smoothstep(0.,.045,rwh))+(1.-smoothstep(0.,.045,1.-rwh)));
        float warped=along+.07*sin(along*1.7+wh*1.1);
        base*=dmask;
        base*=1.-.62*seam*(.65+.35*mnoise(vec2(along*2.1,brow*3.7)));
        float south=smoothstep(.55,.85,-world_n.z);
        float chalk=dot(base,vec3(.333));
        base=mix(base,mix(vec3(chalk),base,.55)*1.12,south*.28);
        // Rusted eave nails: small heads; only 20% weep a short stain <= .25 opacity.
        float nc=floor(warped*2.05);
        float nj=.16+.68*mhash(vec2(nc,7.7));
        float ndist=abs(fract(warped*2.05)-nj)/2.05;
        float ny=top-(.26+.16*mhash(vec2(nc,13.1)));
        float ndot=1.-smoothstep(.0042,.0068,length(vec2(ndist,ny)));
        float nsel=step(.80,mhash(vec2(nc,23.3)));
        float nwidth=.0018+.0032*mhash(vec2(nc,27.1));
        float nlen=.03+.12*mhash(vec2(nc,19.4));
        float nrun=nsel*(1.-smoothstep(nwidth*.25,nwidth,ndist))*smoothstep(-.003,.007,ny)*(1.-smoothstep(.45,1.,clamp(ny/max(nlen,.02),0.,1.)));
        float rust=max(ndot*.72,nrun*.25);
        base=mix(base,vec3(.24,.12,.06)*(.78+.35*lum),rust);
        // Secondary: lower 0-55 cm mud speckle (2-10 mm) at <= .35 opacity,
        // sparser upward.
        if (wh<.56) {
            float up=clamp(wh/.55,0.,1.);
            float prob=mix(.72,.06,up);
            vec2 sc=vec2(along*13.,wh*12.);
            vec2 ci=floor(sc);
            float h1=mhash(ci+vec2(3.1,7.7));
            float h2=mhash(ci+vec2(11.3,2.9));
            float h3=mhash(ci+vec2(5.7,17.1));
            float h4=mhash(ci+vec2(19.3,8.3));
            vec2 ctr=ci+vec2(.2+.6*h1,.2+.6*h2);
            vec2 q=(sc-ctr)/vec2(13.,12.);
            float r=mix(.0015,.0050,h3);
            float splat=step(1.-prob,h4)*(1.-smoothstep(r*.65,r,length(q)));
            base=mix(base,vec3(.30,.24,.17),splat*.35);
        }
        // Moss only on clapboard seams in the lower 25 cm, at half saturation.
        float moss_low=1.-smoothstep(.20,.29,wh);
        float moss_patch=smoothstep(.28,.68,mnoise(vec2(along*2.4+4.1,wh*3.2)));
        float moss_amt=moss_low*seam*moss_patch;
        base=mix(base,base*vec3(.64,.66,.55),moss_amt*.55);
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
