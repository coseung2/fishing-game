shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D dry_color : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D dry_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D dry_orm : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D wet_color : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D wet_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D wet_orm : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float tide_y = 0.0;
uniform float transition_m : hint_range(0.01,0.30,0.005) = 0.11;
// 0 day, 1 full night. At night the sky ambient is nearly gone; this faint
// cool floor matches the flat's own night mud (TidalMud.gdshader night_e) so
// shaded stone faces read as dark rock, not pure black.
uniform float night_wet = 0.0;
// Waterline band on the stones: the wet, darker skin a few cm above the
// surface, deeper on the ebb. water_y is the outer surface, inner_lag the
// raised water inside the ring; wet_above is the band's height.
uniform float water_y = 0.0;
uniform float inner_lag = 0.0;
uniform float wet_above = 0.06;
// Reflection copy: the water's mirror sees only the part above the surface,
// and the eye's own view skips this copy entirely.
uniform float mirror_only = 0.0;
// -1: tidal elevation; 0=A only; 1=B only. Optional per placed GeometryInstance3D.
instance uniform float fixed_wetness : hint_range(-1.0,1.0,0.01) = -1.0;
varying float world_y;
varying vec2 world_xz;
varying float wet_wobble;
varying float cap_stone;
void vertex(){
	world_y=(MODEL_MATRIX*vec4(VERTEX,1.0)).y;
	world_xz=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
	// The weir wall packs one value per stone into INSTANCE_CUSTOM.r (0..1):
	// its own +/-8 cm shift so the tide line is never a ruled ring.
	wet_wobble=(INSTANCE_CUSTOM.r*2.0-1.0)*0.08;
	cap_stone=clamp(INSTANCE_CUSTOM.g,0.0,1.0);
}
void fragment(){
	if (mirror_only > 0.5 && (CAMERA_POSITION_WORLD.y >= 0.0 || world_y < water_y)) discard;
    float tide=tide_y+wet_wobble;
    float w=fixed_wetness>=0.0 ? clamp(fixed_wetness,0.0,1.0) : (1.0-smoothstep(tide-transition_m*0.5,tide+transition_m*0.5,world_y));
    // The waterline wet band follows the surface as it rises and falls and
    // stays higher after the ebb; it darkens the dry skin but does not erase
    // the sunlit dry top above it.
    float inside=1.0-smoothstep(6.9,7.25,length(world_xz-vec2(13.0,-10.0)));
    float band_top=mix(water_y,inner_lag,inside)+wet_above+wet_wobble*0.5;
    w=max(w,1.0-smoothstep(band_top-0.022,band_top,world_y));
    vec3 p=mix(texture(dry_orm,UV).rgb,texture(wet_orm,UV).rgb,w);
    ALBEDO=mix(texture(dry_color,UV).rgb,texture(wet_color,UV).rgb,w);
    // Loose chips resting on the crest keep the wall's own damp darkness; the
    // sun still catches their dry upper faces through the lighting.
    ALBEDO*=mix(1.0,0.70,cap_stone);
    AO=p.r; ROUGHNESS=max(0.70,p.g); METALLIC=0.0; SPECULAR=0.05;
    EMISSION=vec3(0.0022,0.0034,0.0056)*night_wet*(0.80+0.25*AO);
    vec3 a=texture(dry_normal,UV).rgb*2.0-1.0;
    vec3 b=texture(wet_normal,UV).rgb*2.0-1.0;
    // Godot imports normals in RGTC/BC5 on some desktop tiers; reconstruct Z from RG.
    a.z=sqrt(max(0.0001,1.0-dot(a.xy,a.xy)));
    b.z=sqrt(max(0.0001,1.0-dot(b.xy,b.xy)));
    NORMAL_MAP=normalize(mix(a,b,w))*0.5+0.5;
    NORMAL_MAP_DEPTH=1.0;
}
