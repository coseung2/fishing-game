shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Brushes run along the member, as do the scanned wood fibres. UVs are in
// metres, with a different scan origin for each plank / shingle / strake.
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 pigment : source_color = vec4(1.0);
uniform float coverage : hint_range(0.0,1.0) = 0.0;
uniform vec2 repeats_per_metre = vec2(0.75);
uniform float normal_depth : hint_range(0.0,1.5) = 0.7;
uniform float rough_floor : hint_range(0.0,1.0) = 0.4;
uniform float metal : hint_range(0.0,1.0) = 0.0;
uniform float ember : hint_range(0.0,4.0) = 0.0;
// 0 = original shared finish, 1 = bridge lacquer, 2 = lantern granite, 3 = lantern crevice moss.
uniform int finish_mode = 0;
uniform sampler2D wear_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying float height_over_lake;
varying flat vec2 stone_tile;
varying vec3 lantern_local;
varying vec3 lantern_normal;
void vertex() {
    height_over_lake = (MODEL_MATRIX * vec4(VERTEX,1.0)).y;
    lantern_local = VERTEX;
    lantern_normal = NORMAL;
    // Stable, per-instance tile selection, independent of camera and time.
    float tile_id = mod(abs(floor(MODEL_MATRIX[3].x * 13.0 + MODEL_MATRIX[3].z * 7.0)),4.0);
    stone_tile = vec2(mod(tile_id,2.0),floor(tile_id*.5));
}

float stone_hash(vec3 p) { return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453); }
float stone_patch(vec3 p) {
    vec3 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
    float a=mix(stone_hash(i),stone_hash(i+vec3(1,0,0)),f.x);
    float b=mix(stone_hash(i+vec3(0,1,0)),stone_hash(i+vec3(1,1,0)),f.x);
    float c=mix(stone_hash(i+vec3(0,0,1)),stone_hash(i+vec3(1,0,1)),f.x);
    float d=mix(stone_hash(i+vec3(0,1,1)),stone_hash(i+vec3(1,1,1)),f.x);
    return mix(mix(a,b,f.y),mix(c,d,f.y),f.z);
}

void fragment() {
    // Lake camera mirror: submerged pile fragments cannot occlude dry
    // reflected bridge/jetty; above-water wet grain stays visible.
    if (CAMERA_POSITION_WORLD.y < -0.015 && height_over_lake < -0.001) discard;
    vec2 uv = UV * repeats_per_metre;
    vec3 scan = texture(grain, uv).rgb;
    vec3 detail = texture(arm, uv).rgb;
    float lightness = dot(scan, vec3(0.2126, 0.7152, 0.0722));
    // Paint colour survives, but the grain's pores and raised wear break its surface.
    float weathering = clamp((1.0-detail.r)*0.19 + (detail.g-0.5)*0.09, 0.0, 0.2);
    float coat = clamp(coverage - weathering*coverage, 0.0, 1.0);
    vec3 bare = mix(vec3(lightness), scan, 0.93);
    vec3 painted = pigment.rgb * clamp(0.68 + 0.60*sqrt(max(0.0,lightness)), 0.66, 1.17);
    // The published Fuji waterline is y=0. A broken, narrow wicking band on
    // piles, gate feet and hulls; no global tint of the shrine or bridge.
    float damp = 1.0 - smoothstep(-0.035, 0.075 + detail.r*0.065, height_over_lake);
    ALBEDO = mix(bare, painted, coat) * (1.0 - 0.26*damp);
    NORMAL_MAP = texture(relief, uv).rgb;
    NORMAL_MAP_DEPTH = normal_depth;
    AO = mix(1.0, detail.r, 0.82);
    ROUGHNESS = clamp(rough_floor + (1.0-rough_floor)*detail.g, 0.20, 0.97) * (1.0 - 0.04*damp);
    METALLIC = metal * (0.65 + 0.35*detail.b);
    SPECULAR = mix(mix(0.18, 0.36, metal), 0.09, damp);
    EMISSION = pigment.rgb * ember * (0.87+0.13*detail.r);
    if (finish_mode == 1) {
        // Actual CC0 worn painted wood scan: rotate its horizontal grain to
        // match the member's long V axis. A thin, irregular lacquer layer
        // exposes the real longitudinal rough_wood fibres beneath it.
        vec2 peel_uv = vec2(UV.y*.76, UV.x*1.85);
        vec3 peeling = texture(wear_scan, peel_uv).rgb;
        float warm_exposed = smoothstep(.012,.108,peeling.r-peeling.b);
        float edge_wear = smoothstep(.10,.35,1.0-detail.r);
        float worn = clamp(warm_exposed*.78 + edge_wear*.26,0.0,.84);
        vec3 lacquer = pigment.rgb * clamp(.69+1.25*lightness,.64,1.12);
        vec3 exposed = scan * vec3(.90,.82,.70);
        // The lower wet band only belongs to the piles/lowest bridge wood.
        float wick = 1.0-smoothstep(-.025,.09+peeling.r*.10,height_over_lake);
        ALBEDO = mix(lacquer,exposed,worn) * mix(vec3(1.0),vec3(.66,.61,.57),wick);
        ROUGHNESS = mix(clamp(.56+detail.g*.28+worn*.12,.60,.94),.48,wick);
        SPECULAR = mix(.075,.14,wick);
        NORMAL_MAP_DEPTH = .68;
        METALLIC = 0.0;
        EMISSION = vec3(0.0);
    } else if (finish_mode == 2) {
        // The atlas has 32px gutters. Derivatives before fract eliminate
        // join seams in the close-up and retain correctly filtered pores.
        vec2 local = UV * repeats_per_metre;
        vec2 stone_uv = stone_tile*.5+vec2(.0625)+fract(local)*.375;
        vec2 dx = dFdx(local)*.375;
        vec2 dy = dFdy(local)*.375;
        vec3 stone = textureGrad(grain,stone_uv,dx,dy).rgb;
        vec3 pores = textureGrad(arm,stone_uv,dx,dy).rgb;
        // 192 texels came from an actual 1.9m/2048px scan: repeat at
        // 178.125mm, giving .928mm/texel instead of magnified mineral bands.
        vec2 macro = local*.41+vec2(.23,.37);
        vec2 macro_uv = stone_tile*.5+vec2(.0625)+fract(macro)*.375;
        vec3 macro_pores = textureGrad(arm,macro_uv,dx*.41,dy*.41).rgb;
        // Local 4–11cm weather mask only modulates the scanned pores; it
        // does not replace grain, normals or roughness with invented noise.
        float patch = .72*stone_patch(lantern_local*9.0)+.28*stone_patch(lantern_local*26.0);
        float stains = smoothstep(.27,.70,patch*.77 + (1.0-macro_pores.r)*1.65);
        vec3 n = normalize(lantern_normal);
        float inside = 1.0-smoothstep(.19,.31,max(abs(lantern_local.x),abs(lantern_local.z)));
        float smoke_zone = smoothstep(1.38,1.58,lantern_local.y)*(1.0-smoothstep(1.66,1.74,lantern_local.y));
        float soot = smoke_zone*inside*(.35+.65*stains)*(1.0-smoothstep(.1,.7,n.y));
        float base_damp = (1.0-smoothstep(.07,.24,lantern_local.y))*(.28+.72*stains);
        float mineral_wash = stains*(.25+.75*max(0.0,n.y));
        vec3 mineral = stone*mix(vec3(.96,.98,.99),vec3(.84,.83,.79),mineral_wash);
        ALBEDO = mineral*mix(vec3(1.0),vec3(.72,.71,.64),base_damp)*mix(1.0,.51,soot)*(1.0-.23*damp);
        NORMAL_MAP = textureGrad(relief,stone_uv,dx,dy).rgb;
        NORMAL_MAP_DEPTH = .67;
        AO = mix(.53,1.0,pores.r)*mix(1.0,.76,soot);
        ROUGHNESS = clamp(.60+.34*pores.g+.035*soot-.06*base_damp,.73,.97);
        SPECULAR = mix(.055,.085,base_damp);
        METALLIC = 0.0;
        EMISSION = vec3(0.0);
    } else if (finish_mode == 3) {
        // Real contact pads are tiny closed 3D shells, with muted living
        // greens from the existing CC0 scan (not an emissive ground blob).
        ALBEDO = mix(scan*vec3(.65,.81,.51),pigment.rgb,.57);
        ROUGHNESS = clamp(.79+.18*detail.g,.84,.98);
        NORMAL_MAP_DEPTH = .34;
        AO = mix(.62,1.0,detail.r);
        METALLIC = 0.0;
        SPECULAR = .055;
        EMISSION = vec3(0.0);
    }
}
