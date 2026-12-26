shader_type spatial;
// Standalone Forward+ asset. UV is grain in physical metres; UV2 is oxidation depth.
// Data maps are linear; this palette uses linear reflectance, not editor sRGB uniforms.
render_mode cull_back;
uniform sampler2D mud_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D mud_height : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D mud_roughness : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D oxidation_control : repeat_disable, filter_linear_mipmap;
uniform vec3 wet_linear = vec3(0.022, 0.021, 0.020);
uniform vec3 cut_ratio = vec3(0.685, 0.806, 0.909);
uniform vec3 oxidized_linear = vec3(0.030, 0.028, 0.025);
uniform float normal_power : hint_range(0.0, 1.0) = 0.76;
uniform float rough_min : hint_range(0.0, 1.0) = 0.35;
uniform float rough_max : hint_range(0.0, 1.0) = 0.5;
void fragment() {
  float ferric = smoothstep(0.08, 0.94, texture(oxidation_control,vec2(fract(UV2.x),clamp(UV2.y,0.002,0.998))).r);
  float grain_h = texture(mud_height, UV).r;
  vec3 reduced = mix(wet_linear * cut_ratio, wet_linear, smoothstep(0.35, 0.53, grain_h));
  ALBEDO = mix(reduced, oxidized_linear, ferric) * (0.95 + 0.10*grain_h);
  ROUGHNESS = clamp(texture(mud_roughness,UV).r + mix(-0.035,0.08,ferric), rough_min, rough_max);
  NORMAL_MAP = texture(mud_normal, UV).rgb;
  NORMAL_MAP_DEPTH = normal_power;
  SPECULAR = mix(0.24,0.18,ferric);
  METALLIC = 0.0;
}
