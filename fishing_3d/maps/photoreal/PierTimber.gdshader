shader_type spatial;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
// renderer: forward_plus
uniform sampler2D wood : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 local;
varying vec3 face;
varying float board;
void vertex() {
    local = VERTEX;
    face = NORMAL;
    board = round((38.87 - MODEL_MATRIX[3].z) * 4.0);
    // Anchor the tangent frame to the grain on the walking surface.
    if (NORMAL.y > 0.9) {
        TANGENT = vec3(1.0,0.0,0.0);
        BINORMAL = vec3(0.0,0.0,-1.0);
    }
}
void fragment() {
    float seed = fract(board * 0.618034 + 0.13);
    float row = mod(board * 7.0, 13.0);
    float cross_grain = abs(face.y) > 0.9 ? -local.z : local.y;
    vec2 coord = vec2(local.x/3.2 + seed, (row+0.5)/13.0 + cross_grain/3.8);
    if (abs(face.x) > 0.9) coord = vec2(local.z,local.y)*0.7 + seed;
    vec3 grain = texture(wood,coord).rgb;
    vec3 orm = texture(arm,coord).rgb;
    float edge = min(1.5-abs(local.x),0.119-abs(local.z));
    float wear = (1.0-smoothstep(.001,.007,edge))*max(face.y,0.0);
    float traffic = (1.0-smoothstep(.25,1.24,abs(local.x)))*max(face.y,0.0);
    vec3 dry = mix(grain,vec3(dot(grain,vec3(.299,.587,.114))),.16+.22*traffic);
    ALBEDO = dry*(.81+.36*seed+.19*traffic+.38*wear);
    NORMAL_MAP = texture(relief,coord).rgb;
    NORMAL_MAP_DEPTH = .88;
    ROUGHNESS = clamp(orm.g-.11*traffic,.38,.96);
    AO = orm.r;
	ALBEDO *= mix(1.0, 0.58, rain_wet);
	ROUGHNESS = mix(ROUGHNESS, 0.34, rain_wet);
}
