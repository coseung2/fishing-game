shader_type spatial;
// renderer: forward_plus
// The solid wood of the bayou's trees. Leaves and moss: maps/photoreal/SprayLeaf.gdshader,
// which leans in the same wind (its lean and stiffness are the numbers below).
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://maps/Wind.gdshaderinc"
global uniform float rain_wet;
global uniform vec3 day_light;
uniform sampler2D base_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool water_stem = true;
// New closed root geometry already carries its fissures and footprint.
// Keep the old vertex swell only for the original coarse boles.
uniform bool modeled_bole = false;
uniform bool mirror_only = false;
// Metres of one bark tile laid from three sides over a foot whose roots no
// unwrapping follows evenly; 0: the model's own UV throughout.
uniform float foot_wrap = 0.0;
uniform float model_height = 20.0;
// start metres, blend half-width, end metres, blend half-width. -1 = unbounded.
uniform vec4 ranges=vec4(-1.,1.,-1.,1.);
uniform float tone=1.0;
// How much of the night's fill reaches the bark: little under a closed wood.
uniform float night_fill=1.0;
// How light the bark is by night against its day: the sky does not find its way
// down into a closed wood, and pale stems stood there like bones.
uniform float night_bark=1.0;
// At least this much of the scan's own colour; 0 weathers it grey as the boles.
uniform float unbleached=0.0;
// The vertex colour is a wash over the bark. Off where it carries wind instead.
uniform bool washed_colour=true;
// World height the yearly flood reaches (metres), -100: none. Below it every
// stem of a flooded forest is stained alike, and above it lichens hold.
uniform float flood_level=-100.0;
uniform float lichen=0.0;
// How much of its own light a stem gives by day, and how far one tree's bark is
// darker or lighter than the next.
uniform float day_fill=1.0;
uniform float motley=0.0;
// Metres a grown modelled bole runs out over the soil in uneven toes:
// without them a straight stem stands there like a post. 0: as it was modelled.
uniform float toes=0.0;
varying flat vec2 per_root;
varying vec3 world_p;
varying float root_height;
varying flat vec2 tree_at;
varying float local_y;
float bhash(vec2 p){ vec3 q=fract(p.xyx*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float bnoise(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); return mix(mix(bhash(i),bhash(i+vec2(1.,0.)),f.x),mix(bhash(i+vec2(0.,1.)),bhash(i+vec2(1.,1.)),f.x),f.y); }

// Noise through the wood itself: no seam round a stem and no streak along it.
float stem_noise(vec3 p){ float k=floor(p.y),f=p.y-k; f=f*f*(3.-2.*f); return mix(bnoise(p.xz+k*vec2(17.3,9.7)),bnoise(p.xz+(k+1.)*vec2(17.3,9.7)),f); }

void vertex() {
    vec3 root=MODEL_MATRIX[3].xyz;
    root_height=root.y;
    if (!washed_colour) COLOR.rgb=vec3(.9);
    tree_at=root.xz;
    float scale_y=length(MODEL_MATRIX[1].xyz);
    float d=distance(root,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
    // Each tree changes LOD at one exact distance. No two trunk meshes are
    // ever drawn over one another, so no dither or dot fringe shows on edges.
    float come=ranges.x<0.?1.:(d>=ranges.x?1.:0.);
    float keep=ranges.z<0.?1.:(d<ranges.z?1.:0.);
    per_root=INSTANCE_CUSTOM.rg;
    if ((mirror_only && CAMERA_POSITION_WORLD.y>=0.) || come<.5 || keep<.5) {
        VERTEX=vec3(0.);
    } else {
        local_y=VERTEX.y;
        float u=clamp(VERTEX.y/model_height,0.,1.);
        vec2 sway=wind_sway(root,model_height*scale_y,TIME,9.2)*min(model_height*scale_y*.075,1.45)*u*u;
        // Same field on limbs, moss roots and tips; no detached clumps.
        VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(sway.x,-dot(sway,sway)*.12,sway.y);
        if (toes>0. && VERTEX.y<1.6) {
            float round_=atan(VERTEX.z,VERTEX.x), own=per_root.x*6.283, at_5=5.*round_+own, at_3=3.*round_-own*1.7;
            float ridge=clamp(.42+.36*cos(at_5)+.26*cos(at_3),0.,1.);
            // A thick bole's reach far, a sapling's hardly.
            float fall=toes*clamp(length(VERTEX.xz)*2.7,.2,1.2)*exp(-3.6*max(VERTEX.y,0.));
            float out_by=fall*(.16+.84*ridge*ridge);
            float turn_by=fall*1.68*ridge*(-1.8*sin(at_5)-.78*sin(at_3));
            vec2 away=normalize(NORMAL.xz+vec2(1e-4));
            NORMAL=normalize(NORMAL+vec3(0.,3.6*out_by,0.)-vec3(-away.y,0.,away.x)*turn_by/max(length(VERTEX.xz),.12));
            VERTEX.xz+=away*out_by;
        }
        // Asymmetric buttress walls and deep flutes low on the wet bole. The
        // old regular cone is pulled in between uneven radiating fins, so the
        // foot reads as a broken stand of walls rather than a turned cone.
        if (model_height>5.0 && !modeled_bole) {
            // Broad, rounded, uneven buttress shoulders over the original
            // flared foot: low bulges shift around the bole with height, never
            // pinching the base into a regular cone or spiking sharp fins.
            float ang=atan(VERTEX.z,VERTEX.x);
            float ph=per_root.x*3.7+per_root.y*2.1;
            float lean_ang=ang+.12*sin(VERTEX.y*.55+ph)+.05*sin(ang*2.+ph*1.3);
            float lump=cos(2.0*lean_ang+ph)+.58*cos(3.0*lean_ang+4.1-ph*.7)+.34*cos(5.0*lean_ang+1.3+ph)+.18*cos(7.0*lean_ang-ph*2.3);
            float shoulders=smoothstep(-1.7,1.55,lump);
            float reach=3.9+.75*sin(ang*2.+ph*2.0);
            float low=1.0-smoothstep(.15,reach,VERTEX.y);
            float core=1.0-smoothstep(2.2,5.0,VERTEX.y);
            float uneven=.55+.45*sin(VERTEX.y*.72+ph*.8+ang*.8);
            // Buttress foot diameter 1.8-3x the stem, varying per tree.
            float fan=1.8+1.2*per_root.y;
            float wall=clamp(.45+.55*shoulders*uneven,0.,1.);
            VERTEX.xz*=1.0-.10*core+low*((fan-1.0)*wall)+.035*core*sin(ang*4.+VERTEX.y*.9+ph);
            // 5-7 deep vertical gutters between buttress walls, 5-14 cm cut
            // into the bole and gone by shoulder height; different per tree.
            float grooves=5.0+floor(per_root.y*2.99);
            float ga=ang+.10*sin(VERTEX.y*.85+ph*.6);
            float gutter=pow(max(0.,cos(grooves*ga+ph*1.7+.45*sin(ang*2.-ph))),3.0);
            float gdepth=(.055+.085*per_root.x)*(1.-smoothstep(.35,3.3,VERTEX.y));
            VERTEX.xz-=normalize(VERTEX.xz+vec2(1e-4))*gutter*gdepth;
        } else if (model_height<3.0) {
            // Root knees: blunt lumpy heads with knuckle lobes, not clean cones.
            float ka=atan(VERTEX.z,VERTEX.x);
            float ks=per_root.x*6.28+per_root.y*3.1;
            float kk=clamp((VERTEX.y+.20)/max(model_height+.20,.3),0.,1.);
            float knuckle=1.+.19*sin(ka*4.+ks)+.11*sin(ka*7.-ks*1.7+VERTEX.y*4.2)+.07*cos(ka*2.+VERTEX.y*8.+ks);
            float crown=1.+.24*smoothstep(.50,.92,kk);
            VERTEX.xz*=knuckle*crown*(1.0+.34*(1.-smoothstep(-.18,.12,VERTEX.y)));
            VERTEX.y+=.035*sin(ka*3.+ks)*sin(kk*PI);
        }
        // Ten per cent of the big cypress have a storm-flattened crown.
        if (INSTANCE_CUSTOM.z>.5 && model_height>5.0) {
            VERTEX.y=min(VERTEX.y,model_height*.80);
        }
        // Five per cent are broken dead snags: lower limbs stay as broken
        // stubs; upper limbs shorten into a ragged, split crown rather than a
        // thick cut cone.
        if (INSTANCE_CUSTOM.w>.5 && model_height>5.0) {
            float ph=per_root.x*3.7+per_root.y*2.1;
            float da=atan(VERTEX.z,VERTEX.x);
            float cut=model_height*(.40+.08*per_root.x)+.028*model_height*sin(da*3.+ph*2.0);
            if (VERTEX.y>cut) {
                // Keep the trunk crown, but draw the long upper boughs in to
                // short broken limb stubs at staggered heights.
                float rmax=.70+.55*(.5+.5*sin(da*3.+ph*1.7));
                float rr=length(VERTEX.xz);
                if (rr>rmax) VERTEX.xz*=rmax/max(rr,.001);
                VERTEX.y=cut+.16+.26*(.5+.5*sin(da*2.+ph))+.12*(.5+.5*sin(da*5.-ph));
            }
            else { VERTEX.y=min(VERTEX.y,cut); }
        }
    }
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment() {
    // The lake camera is mirrored below y=0. Submerged flutes must not
    // occlude it; ordinary eye shots keep the underwater stem and all geometry.
    if (water_stem && CAMERA_POSITION_WORLD.y<-.01 && world_p.y<-.018) discard;
    vec3 texel=texture(base_map,UV).rgb; vec3 nr=texture(relief_map,UV).rgb;
    vec3 arm=texture(orm_map,UV).rgb;
    float foot=foot_wrap>0. ? 1.-smoothstep(1.42,1.85,local_y) : 0.;
    vec3 lp=(world_p-vec3(tree_at.x,0.,tree_at.y))/max(foot_wrap,.01)+vec3(per_root.x*7.3,per_root.y*3.1,per_root.x*4.7);
    vec3 lx=dFdx(lp),ly=dFdy(lp);
    if(foot>0.){
        vec3 gn=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz);
        vec3 w=pow(abs(gn),vec3(5.)); w/=w.x+w.y+w.z;
        // The bark tile is twice as tall as wide; its height runs up the bole.
        const vec2 T=vec2(1.,-.5);
        vec2 a=lp.zy*T,b=lp.xy*T,c=lp.xz*vec2(1.,.5);
        vec2 ax=lx.zy*T,ay=ly.zy*T,bx=lx.xy*T,by=ly.xy*T,cx=lx.xz*vec2(1.,.5),cy=ly.xz*vec2(1.,.5);
        vec3 col=textureGrad(base_map,a,ax,ay).rgb*w.x+textureGrad(base_map,b,bx,by).rgb*w.z+textureGrad(base_map,c,cx,cy).rgb*w.y;
        vec3 orm=textureGrad(orm_map,a,ax,ay).rgb*w.x+textureGrad(orm_map,b,bx,by).rgb*w.z+textureGrad(orm_map,c,cx,cy).rgb*w.y;
        vec2 na=textureGrad(relief_map,a,ax,ay).rg*2.-1.,nb=textureGrad(relief_map,b,bx,by).rg*2.-1.,nc=textureGrad(relief_map,c,cx,cy).rg*2.-1.;
        vec3 bent=vec3(0.,na.y,na.x)*w.x+vec3(nb.x,nb.y,0.)*w.z+vec3(nc.x,0.,-nc.y)*w.y;
        bent-=gn*dot(bent,gn);
        texel=mix(texel,col,foot); arm=mix(arm,orm,foot);
        NORMAL=normalize((VIEW_MATRIX*vec4(gn+bent*.52*foot,0.)).xyz);
        nr.rg=mix(nr.rg,vec2(.5),foot);
    }
    vec2 xy=nr.rg*2.-1.;
    NORMAL_MAP=vec3(nr.rg,.5+.5*sqrt(max(0.,1.-dot(xy,xy))));
    float wet=clamp(rain_wet,0.,1.);
    // Lichen and split fibre, twice and three times as light as the bark, stood
    // on it like flecks of paint: what is over the bark's own tone comes down.
    const vec3 EYE=vec3(.2126,.7152,.0722);
    float own_tone=dot(textureLod(base_map,vec2(.5),10.).rgb,EYE)*1.25;
    float light=dot(texel,EYE);
    float over=max(light-own_tone,0.);
    texel*=(light-over*.72)/max(light,.001);
    float bleached=dot(texel,vec3(.2126,.7152,.0722));
    // Weathered grey on some, still red where the bark has stripped on others.
    vec3 bark=mix(vec3(bleached)*vec3(1.08,1.02,.93),texel,max(mix(.26,.66,per_root.x*per_root.x),unbleached))*mix(1.02,1.25,per_root.y);
    bark*=mix(1.,mix(.78,1.28,fract(per_root.x*7.31+per_root.y*3.17)),motley);
    // A broken dark water mark climbs 20-40 cm up every wet stem and piling,
    // with a thin moss collar just above it.
    // Water mark 30-60 cm above the lake, its upper boundary broken across
    // 10-35 cm by fbm and speckle instead of a knife line.
    vec2 wp=world_p.xz;
    float bn1=bnoise(wp*4.7); float bn2=bnoise(wp*15.3); float bn3=bnoise(wp*41.);
    float lip=.40+(bn1-.5)*.16+(bn2-.5)*.08+(arm.r-.65)*.06+per_root.y*.06;
    float edge_w=.10+.25*bn3;
    float wash=1.-smoothstep(lip-edge_w*.20,lip+edge_w*.85,world_p.y);
    wash*=mix(.68,1.0,smoothstep(.22,.62,bn2*.62+bn1*.38+(bn3-.5)*.22));
    float trunk=model_height>5.0 ? 1. : 0.;
    float stem_dry=1.-smoothstep(.15,.44,root_height);
    wash*=trunk*stem_dry;
    float moss_band=trunk*smoothstep(lip+.02,lip+.10,world_p.y)*(1.-smoothstep(lip+.16,lip+.34,world_p.y))*stem_dry*(.35+.65*smoothstep(.32,.76,arm.g));
    // The stain follows the world water level, not a fixed height up each trunk.
    // Where the whole foot was under water for months the mark at today's level,
    // and the mud's rim below, are only a shade darker than the stain above.
    float stained=flood_level>-50. ? .45 : 1.;
    wash*=stained;
    ALBEDO=bark*COLOR.rgb*tone*mix(vec3(.94, .95, .92),vec3(.26,.32,.22),wash)*(1.-wet*.17);
    ALBEDO=mix(ALBEDO,bark*COLOR.rgb*tone*vec3(.46,.53,.35),moss_band*.68);
    if (flood_level>-50.0) {
        vec2 round_stem=world_p.xz-tree_at;
        float girth=atan(round_stem.y,round_stem.x);
        // Seamless round the stem: noise over the circle, not the angle.
        vec2 ring=vec2(cos(girth),sin(girth))*1.9+per_root*17.0;
        float high=world_p.y;
        // The stain ran down and was drawn up the furrows: long tongues, no edge.
        float ragged=.34*(bnoise(ring*2.1+high*.4)-.5)+.40*(bnoise(ring*8.0+high*.5)-.5)+.26*(arm.g-.6);
        float under=1.-smoothstep(-.34,.26,high-flood_level-ragged);
        // Each year's last standing water left its own fainter line below.
        float lower=.5+.5*sin((high+ragged)*9.2+per_root.x*2.0);
        ALBEDO*=mix(vec3(1.),vec3(.60,.54,.47)*mix(.93,1.06,lower),under*.78);
        ALBEDO=mix(ALBEDO,max(ALBEDO,texel*vec3(.17,.15,.125)),under);
        // Crusts no bigger than a hand, grey-green, following the bark, off the wet.
        float reach=distance(world_p,CAMERA_POSITION_WORLD);
        if (lichen>0.0 && reach<34.0) {
            vec3 on=vec3(round_stem,high).xzy+vec3(per_root.x*31.0,0.,per_root.y*17.0);
            float crowd=stem_noise(on*1.5);
            float crust=stem_noise(on*vec3(13.0,8.0,13.0))+.55*(stem_noise(on*37.0)-.5)+.30*(arm.g-.6);
            float spot=smoothstep(.60,.92,crust+.50*(crowd-.62));
            vec3 pale=mix(vec3(1.00,1.03,.93),vec3(.74,.86,.66),smoothstep(.38,.60,stem_noise(on*2.7+5.0)));
            vec3 lich=pale*mix(dot(ALBEDO,EYE)*1.12,.20,.30);
            ALBEDO=mix(ALBEDO,lich,spot*lichen*(1.-under)*smoothstep(.05,.5,high-flood_level)*(1.-smoothstep(22.,34.,reach)));
        }
    }
    // Knees and buttress feet sink into mud with a dark contact rim.
    float contact=trunk>0.5 ? (1.-smoothstep(0.0,.65,local_y)) : (1.-smoothstep(-.12,.26,local_y));
    contact*=stained;
    ALBEDO=mix(ALBEDO,ALBEDO*vec3(.55,.50,.42),contact*.62);
    // Grooves stay readable in deep shade without lifting the sunlit bark.
    AO=mix(1.,arm.r,.40)*mix(1.,.56,contact);AO_LIGHT_AFFECT=mix(.15,.62,contact);ROUGHNESS=clamp(mix(.61,.96,arm.g)-wash*.22-wet*.13,.44,.97);
    NORMAL_MAP_DEPTH=water_stem?.85:.52;SPECULAR=mix(.075,.20,wash);
    // A gentle sky-and-bounce fill on shaded bark, so grooves stay readable
    // under the canopy without lifting the sky, fog or sunlit wood.
    float nightfill=1.0-smoothstep(.14,.52,dot(day_light,vec3(.333)));
    EMISSION=bark*COLOR.rgb*tone*(vec3(.105,.112,.105)*day_light*day_fill+vec3(.055,.068,.075)*nightfill*night_fill)*(1.-wash*.55);
    ALBEDO*=mix(1.0,night_bark,nightfill);
}
