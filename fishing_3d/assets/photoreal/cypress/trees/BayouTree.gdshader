shader_type spatial;
// renderer: forward_plus
// Wholly modeled bark, spray and moss volumes. Nothing faces the camera.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://maps/Wind.gdshaderinc"
global uniform float rain_wet;
uniform sampler2D base_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform int tissue = 0; // 0 scanned bark, 1 green crown, 2 silver bromeliad
uniform bool water_stem = true;
uniform bool mirror_only = false;
uniform float model_height = 20.0;
// start metres, blend half-width, end metres, blend half-width. -1 = unbounded.
uniform vec4 ranges=vec4(-1.,1.,-1.,1.);
varying flat vec2 weights;
varying flat vec2 per_root;
varying vec3 world_p;
varying float root_height;

void vertex() {
    vec3 root=MODEL_MATRIX[3].xyz;
    root_height=root.y;
    float scale_y=length(MODEL_MATRIX[1].xyz);
    float d=distance(root,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
    weights.x=ranges.x<0. ? 1. : smoothstep(ranges.x-ranges.y,ranges.x+ranges.y,d);
    weights.y=ranges.z<0. ? 0. : smoothstep(ranges.z-ranges.w,ranges.z+ranges.w,d);
    per_root=INSTANCE_CUSTOM.rg;
    if ((mirror_only && CAMERA_POSITION_WORLD.y>=0.) || weights.x<=0. || weights.y>=1.) {
        VERTEX=vec3(0.);
    } else {
        float u=clamp(VERTEX.y/model_height,0.,1.);
        vec2 sway=wind_sway(root,model_height*scale_y,TIME,9.2)*min(model_height*scale_y*.075,1.45)*u*u;
        // Same field on limbs, bromeliad roots and tips; no detached clumps.
        VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(sway.x,-dot(sway,sway)*.12,sway.y);
    }
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment() {
    if (weights.x<1. || weights.y>0.) {
        float pick=fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
        if (pick>=weights.x || pick<weights.y) discard;
    }
    // The lake camera is mirrored below y=0. Submerged flutes must not
    // occlude it; ordinary eye shots keep the underwater stem and all geometry.
    if (water_stem && CAMERA_POSITION_WORLD.y<-.01 && world_p.y<-.018) discard;
    vec3 texel=texture(base_map,UV).rgb; vec3 nr=texture(relief_map,UV).rgb;
    vec2 xy=nr.rg*2.-1.;
    NORMAL_MAP=vec3(nr.rg,.5+.5*sqrt(max(0.,1.-dot(xy,xy))));
    float wet=clamp(rain_wet,0.,1.);
    if (tissue==0) {
        vec3 arm=texture(orm_map,UV).rgb;
        float bleached=dot(texel,vec3(.2126,.7152,.0722));
        vec3 bark=mix(vec3(bleached)*vec3(1.035,.99,.92),texel,.73);
        float lip=-.026+sin(world_p.x*3.7+world_p.z*1.8)*.032+sin(world_p.z*11.3+world_p.x*6.7)*.016+(arm.r-.65)*.085+per_root.y*.11;
        float wash=water_stem ? (1.-smoothstep(lip,lip+.21,world_p.y))*(1.-smoothstep(.15,.40,root_height)) : 0.;
        // The stain follows the world water level, not a fixed height up each trunk.
        ALBEDO=bark*COLOR.rgb*mix(vec3(.94, .95, .92),vec3(.45,.49,.43),wash)*(1.-wet*.17);
        AO=mix(1.,arm.r,.72);ROUGHNESS=clamp(mix(.61,.96,arm.g)-wash*.22-wet*.13,.44,.97);
        NORMAL_MAP_DEPTH=water_stem?.85:.52;SPECULAR=mix(.075,.20,wash);
    } else {
        vec3 pigment=COLOR.rgb*(.92+.14*per_root.x);
        if (tissue==1) pigment*=mix(vec3(.94,1.01,.93),vec3(1.02,1.02,.93),per_root.y);
        ALBEDO=pigment*clamp(texel*1.63,vec3(.74),vec3(1.20))*(1.-wet*.12);
        NORMAL_MAP_DEPTH=tissue==2?.26:.35;
        ROUGHNESS=clamp(nr.b+(tissue==2?.10:0.)-wet*.11,.61,.95);
        SPECULAR=tissue==2?.030:.020; BACKLIGHT=ALBEDO*(tissue==2?.050:.095);
    }
}
