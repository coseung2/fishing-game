// renderer: forward_plus
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D albedo_scan : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D normal_scan : hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D arm_scan : filter_linear_mipmap_anisotropic,repeat_enable;
uniform vec4 pigment : source_color=vec4(1.);
uniform float coating : hint_range(0,1)=0.;
uniform float normal_relief : hint_range(0,1.5)=.62;
uniform float rough_floor : hint_range(0,1)=.32;
uniform float metallic_mix : hint_range(0,1)=0.;
uniform float water_stain : hint_range(0,1)=.0;
uniform vec2 repeat_m=vec2(.75);
// Every board's grain runs along V. A scan whose grain runs along U is laid turned.
uniform bool grain_across=false;
varying vec3 wp;
void vertex(){ wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment(){
    // Main camera sees the live submerged logs. The mirrored pass sees their
    // real emergent part only, even when a single closed mesh straddles y=0.
    if ((CAMERA_VISIBLE_LAYERS & 4u)==0u && wp.y < -.02) discard;
    vec2 uv=UV*repeat_m;
    if (grain_across) uv=uv.yx;
    vec3 c=texture(albedo_scan,uv).rgb;
    vec3 pbr=texture(arm_scan,uv).rgb;
    float luminance=dot(c,vec3(.2126,.7152,.0722));
    // Abrasion follows valleys and board-to-board variation in the measured scan.
    float exposed=smoothstep(.12,.42,luminance)*(.12+.52*(1.-pbr.r));
    vec3 coated=pigment.rgb*(.68+.66*sqrt(max(luminance,0.)));
    vec3 base=mix(c,coated,coating*(1.-exposed));
    float tide=.076+.044*pbr.r+.027*sin(wp.x*3.1+wp.z*1.6);
    float wet=water_stain*(1.-smoothstep(-.022,tide,wp.y));
    float mark=water_stain*(1.-smoothstep(.005,.043,abs(wp.y-tide)));
    ALBEDO=base*mix(1.,.68,wet)*mix(1.,.88,mark);
    vec3 bump=texture(normal_scan,uv).rgb;
    NORMAL_MAP=grain_across ? vec3(1.-bump.g,1.-bump.r,bump.b) : bump;
    NORMAL_MAP_DEPTH=normal_relief;
    ROUGHNESS=clamp(rough_floor+(1.-rough_floor)*pbr.g-.145*wet,.17,.98);
    AO=mix(1.,pbr.r,.83);
    METALLIC=metallic_mix*(.64+.36*pbr.b);
    SPECULAR=.245+.19*metallic_mix;
}
