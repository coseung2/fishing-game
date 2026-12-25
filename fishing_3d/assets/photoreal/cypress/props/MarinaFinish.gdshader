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
uniform vec3 weather_center = vec3(0.0);
uniform vec2 weather_half = vec2(1.0);
uniform float quiet_night = 0.0;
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
        // Years of sun and rain: the tan goes to silver grey, more on some
        // boards than others; the grain opens in long checks; green sits in
        // the damp edges beside each gap. Rust bleeds a little along the grain
        // from the nails.
        float across=ruv*BOARD_W;
        float board=mhash(vec2(row*5.3+1.7,3.1));
        float grey_by=(.34+.46*board)*(.80+.40*mnoise(vec2(along*.7+row*9.1,row*3.3)));
        base=mix(base,vec3(dot(base,vec3(.2126,.7152,.0722)))*vec3(1.02,1.0,.945)*1.04,clamp(grey_by,0.,.82));
        base*=.86+.26*mhash(vec2(row*2.9,board*17.));
        float fine=(across+.0035*mnoise(vec2(along*1.7,row*4.9)))*390.;
        float near=1.-smoothstep(.45,1.3,fwidth(fine));
        float check=mnoise(vec2(along*2.3+row*31.7,fine));
        check=smoothstep(.80,.93,check)*smoothstep(.34,.62,mnoise(vec2(along*1.1+row*7.7,row*5.1+floor(ruv*3.))));
        base*=1.-.50*check*near;
        float gap=1.-smoothstep(.0,.15,min(ruv,1.-ruv));
        float green=gap*smoothstep(.40,.68,mfbm(vec2(along*1.9+row*2.3,row*1.7+3.)));
        base=mix(base,base*vec3(.50,.58,.36),green*.72);
        float bleed=(1.-smoothstep(.002,.009,du))*(1.-smoothstep(.0,.075,dv))*step(.35,mhash(vec2(row,floor(along/.90+.5))));
        base=mix(base,base*vec3(.62,.40,.28),bleed*.55);
        base *= mix(1.0,.50,nail);
    }
    // Corrugated roof iron: rust in uneven blooms of every size, joined here and
    // lone there, darker at the heart and orange at the rim. No sheet or row
    // sets where it falls, so it never repeats.
    if (metal>.55 && metal<.70 && wicks<.01 && ember<.01 && world_at.y>3.0) {
        vec2 q=world_at.xz*.62;
        q+=1.3*vec2(mnoise(q*1.7+4.1),mnoise(q*1.7+19.3));
        float bloom=mfbm(q)*.74+mfbm(world_at.xz*3.9+7.)*.26;
        float rust=smoothstep(.485,.60,bloom);
        float heart=smoothstep(.57,.72,bloom);
        vec3 iron=mix(vec3(.205,.108,.058),vec3(.105,.056,.036),heart)*(.72+.55*lum);
        base=mix(base,iron,rust*.72);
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
    // Exterior bait-shop wall: r20 paint with only a gentle bottom-to-top
    // darkening (.80 at the foot to 1.0 above 90 cm, no contour), a +-6% tone
    // per board, and a faint 1 cm shadow under each clapboard seam.
    if (weather>0.0 && abs(world_n.y)<.88) {
        float wh=world_at.y-weather_base;
        float rwh=fract(wh/.1765);
        float brow=floor(wh/.1765);
        float along=world_at.x*.92+world_at.z*1.08;
        base *= 1.+.06*(mnoise(vec2(along*.33+brow*9.7,brow*4.3))*2.-1.);
        base *= .80+.20*smoothstep(0.,1.25,wh);
        float below_seam=smoothstep(.930,.955,rwh)*(1.-smoothstep(.985,1.,rwh));
        // Old paint lets go board by board: along the lower lip where rain
        // hangs, most near the ground, showing greyed wood with a thin lifted
        // edge. Each board has its own share, so it never reads as a stain.
        float own_wear=mhash(vec2(brow*3.1,floor(along/2.4+mhash(vec2(brow,7.))*3.)));
        float low=1.-smoothstep(.1,2.1,wh);
        float lip=1.-smoothstep(.0,.55,rwh);
        float flake=mfbm(vec2(along*2.6+brow*17.3,rwh*1.5+brow*5.1))*.62+mfbm(vec2(along*11.+brow*3.7,rwh*5.+brow))*.38;
        float hold=.752-.115*low-.075*lip-.085*own_wear;
        float soft=max(.012,fwidth(flake));
        float peel=smoothstep(hold,hold+soft,flake);
        float lifted=smoothstep(hold-.030-soft,hold-.004,flake)*(1.-peel);
        vec3 grey_wood=mix(vec3(lum),bare,.45)*vec3(.98,.97,.94)*1.12;
        base=mix(base*(1.-.10*lifted),grey_wood,peel*.90);
        // Splashed soil and a little algae on the lowest two boards.
        float splash=(1.-smoothstep(.02,.42,wh+.16*(mnoise(vec2(along*1.9,2.))-.5)));
        base=mix(base,base*vec3(.62,.63,.50),splash*.75);
        base *= 1.-.20*below_seam;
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
        // The timbers and the tin's underside stand above that box but still
        // under the roof: the sky reaches them only from the open sides, least
        // near the ridge. The lamps' own light is left alone.
        float roof_y=floor_y+4.27-.314*abs(world_at.x);
        float loft=smoothstep(3.4,4.1,world_at.y)*(1.-smoothstep(roof_y+.02,roof_y+.12,world_at.y));
        loft*=1.-smoothstep(.45,.75,world_n.y)*smoothstep(roof_y-.16,roof_y-.06,world_at.y);
        loft*=1.-smoothstep(4.6,4.95,abs(world_at.x));
        shelter_occ*=mix(1.,mix(.86,.68,smoothstep(.2,3.6,min(depth_edge,3.6))),loft);
    }
    // The painted side wall is a flat plane. Board-end bevels otherwise
    // face the night sky and read as a row of white vertical dashes; keep
    // the lighting normal on the wall's horizontal face direction.
    NORMAL_MAP=texture(normal_scan,uv).rgb;
    if (weather>0.0) {
        // Painted siding is a flat wall plane; clapboard board-end faces point
        // along the wall and caught the night sky as a row of white vertical
        // dashes (quiet_night alone did not stop them). Use the nearest wall
        // face's outward normal instead.
        vec2 q=abs(world_at.xz-weather_center.xy)/max(weather_half,vec2(.01));
        vec3 fw=(q.x>q.y) ? vec3(sign(world_at.x-weather_center.x),0.,0.) : vec3(0.,0.,sign(world_at.z-weather_center.y));
        NORMAL=normalize((VIEW_MATRIX*vec4(fw,0.)).xyz);
        NORMAL_MAP=vec3(.5,.5,1.);
    }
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
    if (weather>0.0) {
        ROUGHNESS=max(ROUGHNESS,.78);
        SPECULAR=min(SPECULAR,.06);
    }
    if (quiet_night>0.001) {
        float night=clamp(quiet_night,0.,1.);
        METALLIC*=1.-night;
        ROUGHNESS=mix(ROUGHNESS,1.,night*.55);
        SPECULAR*=mix(1.,.0,night);
    }
    EMISSION=emis;
}
