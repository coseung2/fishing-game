shader_type spatial;
// Forward+ only. Actual closed branch envelopes, never a camera billboard.
// The atlas contains six orthographic projections of each real 3D branch.
// Alpha scissor is isolated from the opaque near/mid wood/foliage shader.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://maps/Wind.gdshaderinc"
global uniform float rain_wet;
uniform sampler2D atlas_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D transition_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool mirror_only=false;
uniform float model_height=7.0;
uniform vec4 ranges=vec4(-1,1,-1,1);
varying flat vec2 lod_weight;
varying flat float far_mix;
varying flat vec3 far_face_normal;
varying flat vec3 far_local_view;
varying flat float far_height_mix;
void vertex(){
 vec3 root=MODEL_MATRIX[3].xyz;
 float s=length(MODEL_MATRIX[1].xyz);
 float d=distance(root,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
 vec2 weights;
 weights.x = ranges.x < 0.0 ? 1.0 : smoothstep(ranges.x-ranges.y,ranges.x+ranges.y,d);
 weights.y = ranges.z < 0.0 ? 0.0 : smoothstep(ranges.z-ranges.w,ranges.z+ranges.w,d);
 lod_weight = weights;
 far_mix = smoothstep(75.0,135.0,d);
 // Actual far envelope view direction in specimen space. The atlas was
 // baked from nominal 10m real source; larger tree instances need smoothly
 // normalized secondary face coverage, not a camera-specific visibility hack.
 far_face_normal = NORMAL;
 far_local_view = normalize(inverse(mat3(MODEL_MATRIX))*(CAMERA_POSITION_WORLD-root));
 far_height_mix = smoothstep(7.0,13.0,s*model_height);
 if((mirror_only&&CAMERA_POSITION_WORLD.y>=0.0)||weights.x<=0.0||weights.y>=1.0){VERTEX=vec3(0.0);}
 else{
  float fraction=clamp(VERTEX.y/model_height,0.0,1.0);
  vec2 push=wind_sway(root,s*model_height,TIME,7.8)*fraction*fraction*s*model_height*.088;
  VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(push.x,-dot(push,push)*.15,push.y);
 }
}
void fragment(){
 if(lod_weight.x<1.0||lod_weight.y>0.0){
  float pick=fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
  if(pick>=lod_weight.x||pick<lod_weight.y)discard;
 }
 // World-stable atlas texel decision. At first far fade (65–75m),
 // the same real mid leaf geometry is sampled. Dense source appears
 // progressively between 75 and 135m without a whole-branch pop.
 vec4 sparse = texture(transition_map,UV);
 vec4 dense = texture(atlas_map,UV);
 float select_dense = fract(52.9829189*fract(dot(floor(UV*1024.0),vec2(.06711056,.00583715))));
 vec4 leaf = select_dense < far_mix ? dense : sparse;
 vec3 components = abs(far_local_view);
 float primary = max(components.x,max(components.y,components.z));
 float secondary = components.x+components.y+components.z-primary-min(components.x,min(components.y,components.z));
 float facing = max(0.0,dot(far_face_normal,far_local_view));
 float normalized_face = min(1.0,sqrt(facing/max(primary,.0001))*(1.0-.30*secondary/max(primary,.0001)));
 float face_weight = mix(1.0,normalized_face,far_height_mix);
 float select_face = fract(52.9829189*fract(dot(floor(UV*1024.0),vec2(.109561,.037227))+13.73));
 if(select_face>=face_weight)discard;
 ALBEDO=leaf.rgb*(1.0-.10*clamp(rain_wet,0.,1.));
 ALPHA=leaf.a;
 ALPHA_SCISSOR_THRESHOLD=.32;
 ROUGHNESS=.91;
 SPECULAR=.025;
 BACKLIGHT=ALBEDO*.10;
}
