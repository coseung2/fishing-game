shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D cloth_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D cloth_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D cloth_orm : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float breeze_metres : hint_range(0.0, 0.06, 0.001) = 0.026;
void vertex() {
    float w = COLOR.g;
    vec3 world_p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
    float p = 2.1*world_p.x + 1.6*world_p.z;
    float broad = sin(TIME * 1.05 + p);
    float ripple = sin(TIME * 2.42 + p * 2.7 + VERTEX.y * 3.8);
    float dz = breeze_metres * (0.73*broad + 0.27*ripple);
    VERTEX.z += w * dz;
    VERTEX.x += w * breeze_metres * 0.21 * sin(TIME*.88 + p - 0.5);
    VERTEX.y += w*w * breeze_metres * .12 * (0.5+0.5*ripple);
}
void fragment() {
    // COLOR.g is *only* mechanical wind data. It never tints the linen or leather.
    ALBEDO = texture(cloth_albedo, UV).rgb;
    NORMAL_MAP = texture(cloth_normal, UV).rgb;
    NORMAL_MAP_DEPTH = 0.8;
    vec3 orm = texture(cloth_orm, UV).rgb;
    AO = orm.r; ROUGHNESS = orm.g; METALLIC = orm.b;
}
