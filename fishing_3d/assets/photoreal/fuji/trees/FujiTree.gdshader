shader_type spatial;
// renderer: forward_plus
// Closed blades/needles provide the silhouette. This shader never faces the eye.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://maps/Wind.gdshaderinc"
global uniform float rain_wet;
uniform sampler2D base_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool wood = false;
uniform bool conifer = false;
uniform bool mirror_only = false;
uniform float model_height = 7.0;
// start m, fade halfwidth, end m, fade halfwidth. Negative end is unbounded.
uniform vec4 ranges = vec4(-1.0,1.0,-1.0,1.0);
varying flat vec2 lod_weight;
varying flat float gold;
varying float local_height;

void vertex() {
    vec3 root = MODEL_MATRIX[3].xyz;
    float s = length(MODEL_MATRIX[1].xyz);
    if (!wood) {
        // Geometry carries its own petiole, so stems and the entire crown keep
        // their real existing scale. Only the single leaf or fascicle shrinks.
        vec3 from_bud = (vec3(UV2.x,COLOR.a,UV2.y)-vec3(.5))*(conifer ? .88 : .16);
        float physical = min(1.0,6.0/max(.1,s*model_height));
        VERTEX -= (1.0-physical)*from_bud;
    }
    local_height = VERTEX.y * s;
    float d = distance(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
    lod_weight.x = ranges.x < 0.0 ? 1.0 : smoothstep(ranges.x-ranges.y, ranges.x+ranges.y, d);
    lod_weight.y = ranges.z < 0.0 ? 0.0 : smoothstep(ranges.z-ranges.w, ranges.z+ranges.w, d);
    gold = INSTANCE_CUSTOM.r;
    if ((mirror_only && CAMERA_POSITION_WORLD.y >= 0.0) || lod_weight.x <= 0.0 || lod_weight.y >= 1.0) {
        VERTEX = vec3(0.0);
    } else {
        float fraction = clamp(VERTEX.y / model_height, 0.0, 1.0);
        vec2 push = wind_sway(root, s * model_height, TIME, 7.8) * fraction * fraction * s * model_height * 0.088;
        // Shared wind of the same rooted wood, foliage, shadow and reflected LOD.
        VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(push.x, -dot(push,push)*0.15, push.y);
    }
}

void fragment() {
    // Adjacent levels select complementary pixels throughout the blend instead
    // of compounding two translucent crowns or snapping a whole tile at 27 m.
    if (lod_weight.x < 1.0 || lod_weight.y > 0.0) {
        float pick = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy),vec2(0.06711056,0.00583715))));
        if (pick >= lod_weight.x || pick < lod_weight.y) discard;
    }
    float wet = clamp(rain_wet,0.0,1.0);
    vec3 col = texture(base_map,UV).rgb;
    if (wood) {
        vec3 arm = texture(orm_map,UV).rgb;
        // Fine grey maple bark uses low-amplitude relief; pine has flaked plates.
        float lum = dot(col,vec3(.2126,.7152,.0722));
        vec3 grey = mix(vec3(lum * 1.16,lum * .99,lum * .96),col,.40);
        vec3 bark = conifer ? mix(vec3(lum),col,.83)*vec3(.78,.80,.78) : grey*.86;
        float foot = 1.0-smoothstep(.03,.52,local_height);
        ALBEDO = bark * COLOR.rgb * mix(vec3(1.0),vec3(.59,.62,.54),foot*.58) * (1.0-.17*wet);
        vec2 wood_xy = texture(relief_map,UV).rg*2.0-1.0;
        NORMAL_MAP = vec3(wood_xy*.5+.5,sqrt(max(0.0,1.0-dot(wood_xy,wood_xy)))*.5+.5);
        NORMAL_MAP_DEPTH = conifer ? 1.0 : .31;
        AO = mix(1.0,arm.r,.52);
        ROUGHNESS = clamp(mix(.70,.98,arm.g)-.12*wet,.50,.99);
        SPECULAR = .08;
    } else {
        vec3 packed = texture(relief_map,UV).rgb;
        vec2 xy = (packed.rg-.5)*2.0;
        NORMAL_MAP = vec3(xy*.5+.5,sqrt(max(0.0,1.0-dot(xy,xy)))*.5+.5);
        NORMAL_MAP_DEPTH = .42;
        // Tissue is a high-frequency modulation around the branch/leaf pigment,
        // not a flat alpha sprite. Lower chlorophyll varies by individual crown.
        vec3 pigment = COLOR.rgb;
        if (!conifer) {
            vec3 amber = vec3(.99*pigment.r,pigment.g+.17*pigment.r,pigment.b*.90);
            pigment = mix(pigment,amber,smoothstep(.12,.92,gold)*.18);
        }
        ALBEDO = pigment * clamp(col*1.72,vec3(.65),vec3(1.26))*(1.0-.10*wet);
        ROUGHNESS = clamp(packed.b-.09*wet,.58,.95);
        SPECULAR = .025;
        BACKLIGHT = ALBEDO * (conifer ? .042 : .15);
    }
}
