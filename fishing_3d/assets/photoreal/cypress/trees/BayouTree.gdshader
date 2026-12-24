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
    vec3 bark=mix(vec3(bleached)*vec3(1.08,1.02,.93),texel,mix(.26,.66,per_root.x*per_root.x))*mix(1.02,1.25,per_root.y);    // A broken dark water mark climbs 20-40 cm up every wet stem and piling.
    float lip=.14+sin(world_p.x*3.7+world_p.z*1.8)*.045+sin(world_p.z*11.3+world_p.x*6.7)*.03+(arm.r-.65)*.05+per_root.y*.05;
    float wash=water_stem ? (1.-smoothstep(lip,lip+.22,world_p.y))*(1.-smoothstep(.15,.40,root_height)) : 0.;
    // The stain follows the world water level, not a fixed height up each trunk.
    ALBEDO=bark*COLOR.rgb*tone*mix(vec3(.94, .95, .92),vec3(.33,.39,.29),wash)*(1.-wet*.17);
    // Grooves stay readable in deep shade without lifting the sunlit bark.
    AO=mix(1.,arm.r,.40);AO_LIGHT_AFFECT=.15;ROUGHNESS=clamp(mix(.61,.96,arm.g)-wash*.22-wet*.13,.44,.97);
    NORMAL_MAP_DEPTH=water_stem?.85:.52;SPECULAR=mix(.075,.20,wash);
    // A gentle sky-and-bounce fill on shaded bark, so grooves stay readable
    // under the canopy without lifting the sky, fog or sunlit wood.
    EMISSION=bark*COLOR.rgb*tone*vec3(.105,.112,.105)*day_light*(1.-wash*.55);
}
