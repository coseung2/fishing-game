shader_type spatial;
// Standalone Forward+ asset. UV is grain in physical metres; UV2 is oxidation depth.
// Data maps are linear; this palette uses linear reflectance, not editor sRGB uniforms.
render_mode cull_back;
uniform sampler2D mud_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D mud_height : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D mud_roughness : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D oxidation_control : repeat_disable, filter_linear_mipmap;
uniform vec3 wet_linear = vec3(0.016, 0.014, 0.012);
uniform vec3 cut_ratio = vec3(0.685, 0.806, 0.909);
uniform vec3 oxidized_linear = vec3(0.019, 0.017, 0.014);
uniform float normal_power : hint_range(0.0, 1.0) = 0.55;
uniform float rough_min : hint_range(0.0, 1.0) = 0.36;
uniform float rough_max : hint_range(0.0, 1.0) = 0.44;
uniform float wet_glint : hint_range(0.0, 2.0) = 0.18;
// Cool sky fill shared with the wet mud at dusk; nearly zero in daylight.
uniform vec3 wet_sky = vec3(0.0);
void fragment() {
  float ferric = smoothstep(0.08, 0.94, texture(oxidation_control,vec2(fract(UV2.x),clamp(UV2.y,0.002,0.998))).r);
  float grain_h = texture(mud_height, UV).r;
  vec3 reduced = mix(wet_linear * cut_ratio, wet_linear, smoothstep(0.35, 0.53, grain_h));
  ALBEDO = mix(reduced, oxidized_linear, ferric) * (0.95 + 0.10*grain_h);
  ROUGHNESS = clamp(texture(mud_roughness,UV).r + mix(-0.035,0.08,ferric), rough_min, rough_max);
  NORMAL_MAP = texture(mud_normal, UV).rgb;
  NORMAL_MAP_DEPTH = normal_power;
  EMISSION = ALBEDO * wet_sky * 1.35;
  SPECULAR = 0.05;
  METALLIC = 0.0;
}
void light() {
  float nl = max(dot(NORMAL, LIGHT), 0.0);
  vec3 L = LIGHT_COLOR * ATTENUATION;
  DIFFUSE_LIGHT += L * nl / PI;
  // Smith GGX wet dielectric glint from the sun; independent of engine sky
  // reflection so the brown mud does not turn blue-grey by day.
  if (nl > 0.0001) {
    vec3 H = normalize(VIEW + LIGHT);
    float nv = max(0.004, dot(NORMAL, VIEW));
    float nh = max(0.0, dot(NORMAL, H));
    float vh = max(0.0, dot(VIEW, H));
    float a = max(0.06, ROUGHNESS * ROUGHNESS);
    float a2 = a * a;
    float dist = a2 / (PI * pow(max(0.003, nh * nh * (a2 - 1.0) + 1.0), 2.0));
    float sv = nl * sqrt(nv * nv * (1.0 - a2) + a2);
    float sl = nv * sqrt(nl * nl * (1.0 - a2) + a2);
    float fres = 0.028 + 0.972 * pow(1.0 - vh, 5.0);
    SPECULAR_LIGHT += L * nl * (dist * 0.5 / max(0.002, sv + sl)) * fres * wet_glint;
  }
}
