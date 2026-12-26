shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D mud_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D mud_fields : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 wet_linear = vec3(0.016,0.014,0.012);
uniform vec3 oxidized_linear = vec3(0.019,0.017,0.014);
uniform float rough_min = 0.36;
uniform float rough_max = 0.44;
// Old sky setter may address this slot; material radiance comes only from lights and probes.
uniform vec3 wet_sky = vec3(0.0);
void fragment() {
 vec3 f=texture(mud_fields,UV).rgb;
 float cut=clamp(UV2.x,0.0,1.0);
 float skin=clamp(UV2.y*(0.74+0.50*f.b),0.0,1.0);
 vec3 fine=wet_linear*mix(vec3(0.95,0.985,1.01),vec3(1.02,1.00,0.99),f.b);
 vec3 reduced=mix(fine,fine*vec3(0.82,0.87,0.92),cut);
 // Keep the top skin closer to the brown surface mud instead of a saturated orange cap.
 vec3 rind=oxidized_linear*vec3(1.48,1.33,1.16);
 // Integration gain: match the agreed day/dusk luminance against the surrounding mud.
 ALBEDO=mix(reduced,rind,skin)*(0.75+0.50*f.r)*0.61;
 // Stronger roughness mottling and relief so the surface does not read as smooth wet stone.
 ROUGHNESS=clamp(mix(0.421,0.365,cut)+0.032*skin+(f.g-0.50)*0.17,rough_min,rough_max);
 NORMAL_MAP=texture(mud_normal,UV).rgb;
 NORMAL_MAP_DEPTH=mix(0.96,0.17,cut)*(1.0-0.18*skin)*1.30;
 SPECULAR=mix(0.22,0.34,cut)*(1.0-0.18*skin)*0.62;
}