shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The original scanning atlas still describes individual joints, knots and
// fasteners. Do not tile its bright red lacquer. Actual bare 2K wood is
// projected on members in object space; long fibres follow slats and legs.
uniform sampler2D old_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D old_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D old_rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_arm : filter_linear_mipmap_anisotropic, repeat_enable;
instance uniform float timber_offset = 0.21;

varying vec3 at_local;
varying vec3 n_local;
varying vec3 to_view_x;
varying vec3 to_view_y;
varying vec3 to_view_z;
void vertex() {
    at_local = VERTEX;
    n_local = NORMAL;
    to_view_x = normalize(MODELVIEW_MATRIX[0].xyz);
    to_view_y = normalize(MODELVIEW_MATRIX[1].xyz);
    to_view_z = normalize(MODELVIEW_MATRIX[2].xyz);
}

void fragment() {
    vec3 p = at_local * 1.37345; // captured GLB 1.16494 m, placed span 1.6 m
    vec3 n = normalize(n_local);
    vec3 weight = pow(abs(n), vec3(6.0));
    weight /= max(.0001,dot(weight,vec3(1.0)));
    vec3 side = sign(n + vec3(.00001));
    vec2 shift = vec2(timber_offset,.37+timber_offset*.53);
    vec2 scale_uv = vec2(.66,1.07); // the scan has horizontal grain (U)
    vec2 ux = vec2(p.y,side.x*p.z)*scale_uv + shift.xy;
    vec2 uy = vec2(p.x,-side.y*p.z)*scale_uv + shift.yx;
    // The backrest and seat span local X; the two cheek frames drop to
    // the ground. Rotate the grain on the upright parts of those cheeks.
    bool upright = abs(at_local.x-.0064)>.527 && (at_local.y<.50 || abs(n.x)>.65);
    vec2 uz = (upright ? vec2(p.y,-side.z*p.x) : vec2(side.z*p.x,p.y))*scale_uv + shift;
    vec3 grain = texture(wood_colour,ux).rgb*weight.x + texture(wood_colour,uy).rgb*weight.y + texture(wood_colour,uz).rgb*weight.z;
    vec3 arm = texture(wood_arm,ux).rgb*weight.x + texture(wood_arm,uy).rgb*weight.y + texture(wood_arm,uz).rgb*weight.z;
    vec2 sx = texture(wood_normal,ux).rg*2.-1.;
    vec2 sy = texture(wood_normal,uy).rg*2.-1.;
    vec2 sz = texture(wood_normal,uz).rg*2.-1.;
    vec3 fine = weight.x*vec3(0.,sx.x,side.x*sx.y) + weight.y*vec3(sy.x,0.,-side.y*sy.y);
    fine += weight.z*(upright ? vec3(-side.z*sz.y,sz.x,0.) : vec3(side.z*sz.x,sz.y,0.));

    vec3 old = texture(old_colour,UV).rgb;
    float old_lum = dot(old,vec3(.2126,.7152,.0722));
    float lum = dot(grain,vec3(.2126,.7152,.0722));
    float worn = smoothstep(.33,.86,n.y)*.22 + .09*arm.g;
    vec3 wood = mix(grain,vec3(lum)*vec3(1.055,1.025,.98),worn);
    // Preserve contrast at joints, not the original red paint everywhere.
    wood *= clamp(.79+1.00*sqrt(max(0.,old_lum)),.76,1.24);
    float old_finish = .05+.10*(1.-smoothstep(-.55,.40,n.y))*(1.-arm.r);
    ALBEDO = mix(wood,mix(vec3(old_lum),old,.22),old_finish);
    vec3 old_arm = texture(old_rough,UV).rgb;
    AO = mix(1.,arm.r,.80)*mix(1.,old_arm.r,.40);
    float original_roughness = old_arm.g;
    ROUGHNESS = clamp(.45+.37*arm.g+.14*original_roughness-.06*worn,.41,.98);
    METALLIC = old_arm.b; // original embedded fasteners; timber stays dielectric.
    SPECULAR = .24;

    // Reorient measured slopes in the chosen object's projection, not the
    // scan atlas' UV tangent directions. Retain the built scan's larger
    // dents underneath; both differences remain under moving sun and sky.
    vec2 od = (texture(old_normal,UV).rg*2.-1.)*.50;
    vec3 coarse = normalize(NORMAL*sqrt(max(.01,1.-dot(od,od))) + TANGENT*od.x + BINORMAL*od.y);
    vec3 d = to_view_x*fine.x + to_view_y*fine.y + to_view_z*fine.z;
    NORMAL = normalize(coarse+.38*(d-coarse*dot(d,coarse)));
}
