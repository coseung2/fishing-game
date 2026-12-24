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
        if (model_height>5.0) {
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
            VERTEX.xz*=1.0-.10*core+low*(.16+.50*shoulders*uneven)+.035*core*sin(ang*4.+VERTEX.y*.9+ph);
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
    float lip=.25+sin(world_p.x*3.7+world_p.z*1.8)*.065+sin(world_p.z*11.3+world_p.x*6.7)*.040+(arm.r-.65)*.06+per_root.y*.05;
    float trunk=model_height>5.0 ? 1. : 0.;
    float stem_dry=1.-smoothstep(.15,.44,root_height);
    float wash=trunk*(1.-smoothstep(lip,lip+.24,world_p.y))*stem_dry;
    float moss_band=trunk*smoothstep(lip+.02,lip+.10,world_p.y)*(1.-smoothstep(lip+.18,lip+.36,world_p.y))*stem_dry*(.40+.60*smoothstep(.32,.76,arm.g));
    // The stain follows the world water level, not a fixed height up each trunk.
    ALBEDO=bark*COLOR.rgb*tone*mix(vec3(.94, .95, .92),vec3(.26,.32,.22),wash)*(1.-wet*.17);
    ALBEDO=mix(ALBEDO,bark*COLOR.rgb*tone*vec3(.46,.53,.35),moss_band*.68);
    // Grooves stay readable in deep shade without lifting the sunlit bark.
    AO=mix(1.,arm.r,.40);AO_LIGHT_AFFECT=.15;ROUGHNESS=clamp(mix(.61,.96,arm.g)-wash*.22-wet*.13,.44,.97);
    NORMAL_MAP_DEPTH=water_stem?.85:.52;SPECULAR=mix(.075,.20,wash);
    // A gentle sky-and-bounce fill on shaded bark, so grooves stay readable
    // under the canopy without lifting the sky, fog or sunlit wood.
    float nightfill=1.0-smoothstep(.14,.52,dot(day_light,vec3(.333)));
    EMISSION=bark*COLOR.rgb*tone*(vec3(.105,.112,.105)*day_light+vec3(.055,.068,.075)*nightfill)*(1.-wash*.55);
}
