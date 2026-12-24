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
uniform bool mirror_only = false;
uniform float model_height = 20.0;
// start metres, blend half-width, end metres, blend half-width. -1 = unbounded.
uniform vec4 ranges=vec4(-1.,1.,-1.,1.);
uniform float tone=1.0;
varying flat vec2 per_root;
varying vec3 world_p;
varying float root_height;

void vertex() {
    vec3 root=MODEL_MATRIX[3].xyz;
    root_height=root.y;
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
        float u=clamp(VERTEX.y/model_height,0.,1.);
        vec2 sway=wind_sway(root,model_height*scale_y,TIME,9.2)*min(model_height*scale_y*.075,1.45)*u*u;
        // Same field on limbs, moss roots and tips; no detached clumps.
        VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(sway.x,-dot(sway,sway)*.12,sway.y);
        // Asymmetric buttress walls and deep flutes low on the wet bole. The
        // old regular cone is pulled in between uneven radiating fins, so the
        // foot reads as a broken stand of walls rather than a turned cone.
        if (water_stem && model_height>5.0) {
            float ang=atan(VERTEX.z,VERTEX.x);
            float ph=per_root.x*3.7+per_root.y*2.1;
            float warp=ang+.14*sin(ang*2.+ph*1.3)+.05*sin(VERTEX.y*.7+ph);
            float fin=max(0.,cos(warp*3.+ph));
            float fin2=max(0.,cos(warp*5.-ph*1.7));
            float ridge=pow(fin,2.6)+.60*pow(fin2,4.0)+.16*max(0.,sin(ang*7.+VERTEX.y*.6+ph));
            float reach=4.0+.9*sin(ang*2.+ph*2.0);
            float low=1.0-smoothstep(.15,reach,VERTEX.y);
            float core=1.0-smoothstep(2.2,5.0,VERTEX.y);
            float height_mod=.64+.36*cos(VERTEX.y*.55+ph*.8);
            float lean=pow(.5+.5*cos(ang+ph*1.9+.25*sin(ang*2.)),2.5);
            VERTEX.xz*=1.0-.42*core+low*(.92*ridge+.66*lean)*height_mod+.035*core*sin(ang*7.+VERTEX.y+ph);
        } else if (water_stem) {
            // Cypress knees: break the single smooth cone into uneven, leaning
            // lumps with fat shoulders and a crooked crown.
            float h=clamp(VERTEX.y/model_height,0.,1.);
            float ang=atan(VERTEX.z,VERTEX.x);
            float ph=per_root.x*5.7+per_root.y*3.3;
            float lump=.55*sin(ang*2.+ph)+.35*sin(ang*3.-ph*1.9)+.20*sin(ang*5.+ph*2.3);
            VERTEX.xz*=1.0+(.30*lump+.10)*mix(1.,.45,h)*(.72+.28*sin(h*4.6+ph*.7));
            VERTEX.x+=model_height*(.22*sin(ph*1.4)-.10*cos(ang*2.+ph))*h*h;
            VERTEX.z+=model_height*(.19*cos(ph*1.9)+.09*sin(ang*3.-ph))*h*h;
            VERTEX.y*=1.0+.11*sin(ang*2.+ph*1.5);
        }
    }
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment() {
    // The lake camera is mirrored below y=0. Submerged flutes must not
    // occlude it; ordinary eye shots keep the underwater stem and all geometry.
    if (water_stem && CAMERA_POSITION_WORLD.y<-.01 && world_p.y<-.018) discard;
    vec3 texel=texture(base_map,UV).rgb; vec3 nr=texture(relief_map,UV).rgb;
    vec2 xy=nr.rg*2.-1.;
    NORMAL_MAP=vec3(nr.rg,.5+.5*sqrt(max(0.,1.-dot(xy,xy))));
    float wet=clamp(rain_wet,0.,1.);
    vec3 arm=texture(orm_map,UV).rgb;
    float bleached=dot(texel,vec3(.2126,.7152,.0722));
    // Weathered grey on some, still red where the bark has stripped on others.
    vec3 bark=mix(vec3(bleached)*vec3(1.08,1.02,.93),texel,mix(.26,.66,per_root.x*per_root.x))*mix(1.02,1.25,per_root.y);    // A broken dark water mark climbs 20-40 cm up every wet stem and piling,
    // with a thin moss collar just above it.
    float lip=.20+sin(world_p.x*3.7+world_p.z*1.8)*.055+sin(world_p.z*11.3+world_p.x*6.7)*.035+(arm.r-.65)*.06+per_root.y*.05;
    float stem_dry=1.-smoothstep(.15,.40,root_height);
    float wash=water_stem ? (1.-smoothstep(lip,lip+.20,world_p.y))*stem_dry : 0.;
    float moss_band=water_stem ? smoothstep(lip+.02,lip+.09,world_p.y)*(1.-smoothstep(lip+.16,lip+.33,world_p.y))*stem_dry*(.35+.65*smoothstep(.35,.78,arm.g)) : 0.;
    // The stain follows the world water level, not a fixed height up each trunk.
    ALBEDO=bark*COLOR.rgb*tone*mix(vec3(.94, .95, .92),vec3(.33,.39,.29),wash)*(1.-wet*.17);
    ALBEDO=mix(ALBEDO,bark*COLOR.rgb*tone*vec3(.43,.49,.33),moss_band*.55);
    // Grooves stay readable in deep shade without lifting the sunlit bark.
    AO=mix(1.,arm.r,.40);AO_LIGHT_AFFECT=.15;ROUGHNESS=clamp(mix(.61,.96,arm.g)-wash*.22-wet*.13,.44,.97);
    NORMAL_MAP_DEPTH=water_stem?.85:.52;SPECULAR=mix(.075,.20,wash);
    // A gentle sky-and-bounce fill on shaded bark, so grooves stay readable
    // under the canopy without lifting the sky, fog or sunlit wood.
    float nightfill=1.0-smoothstep(.14,.52,dot(day_light,vec3(.333)));
    EMISSION=bark*COLOR.rgb*tone*(vec3(.105,.112,.105)*day_light+vec3(.150,.178,.190)*nightfill)*(1.-wash*.55);
}
