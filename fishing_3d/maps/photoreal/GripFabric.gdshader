shader_type spatial;
// Local millimetres keep stitches fixed to the glove through casting and recoil.
varying vec3 cloth;
void vertex() {
    cloth = VERTEX * 1000.0;
}
void fragment() {
    vec3 axis = normalize(vec3(0.7, -0.53, 0.68));
    vec3 offset = cloth - vec3(82.0, -43.0, 57.0);
    float along = dot(offset, axis);
    float across = dot(offset, normalize(vec3(0.68, 0.0, -0.7)));
    float sleeve = smoothstep(9.0, 18.0, along);
    float cuff = 1.0 - smoothstep(12.0, 16.0, abs(along));
    vec2 uv = mix(vec2(cloth.z, cloth.x + cloth.y), vec2(along, across), sleeve);
    vec2 thread = uv / vec2(1.2, 1.6);
    vec2 visibility = vec2(1.0) - smoothstep(vec2(0.2), vec2(0.52), fwidth(thread));
    vec2 weave = cos(thread * 6.2831853) * visibility;
    float rib = cos(across * 1.85) * (1.0 - smoothstep(0.7, 1.7, fwidth(across)));
    float seam = 1.0 - smoothstep(0.5, 1.2 + fwidth(along), abs(abs(along) - 9.0));
    float stitch = smoothstep(-0.6, 0.1, cos(across * 1.55)) * seam;
    float grain = mix(weave.x * weave.y, rib, cuff);
    ALBEDO = pow(COLOR.rgb, vec3(2.2)) * (1.0 + 0.14 * grain - 0.32 * seam) + vec3(0.105,0.083,0.051) * stitch;
    ROUGHNESS = clamp(0.75 + sleeve * 0.13 + grain * 0.08, 0.55, 0.98);
    if (UV.x <= -1.0) {
        float lengthwise = UV.x + 2.0;
        float curve = UV.y + .28*sin(4.2*lengthwise);
        float edge = abs(curve) - .46;
        float panel = smoothstep(-.03,.03,edge);
        float border = 1.0-smoothstep(.012,.045+fwidth(edge),abs(edge));
        float seam_thread = (1.0-smoothstep(.006,.028+fwidth(edge),abs(edge+.075))) * smoothstep(-.28,.3,cos(lengthwise*205.0));
        ALBEDO = mix(vec3(.034,.039,.045),vec3(.073,.083,.052),panel)*(1.0+.18*grain-.48*border);
        ALBEDO += vec3(.083,.077,.064)*seam_thread;
        ROUGHNESS = .71+.1*grain;
    }
    if (UV.x >= 0.0) {
        float t = UV.x;
        float side = abs(UV.y);
        float joint = min(abs(t-0.333),abs(t-0.667));
        float seam_dist = min(joint-0.018-side*side*0.038, (0.73-side)*0.15);
        float aa = clamp(fwidth(seam_dist),0.002,0.035);
        float pad = smoothstep(-aa,aa,seam_dist);
        float suede = smoothstep(0.63,0.67,t);
        float piping = 1.0 - smoothstep(0.01,0.04+fwidth(side),abs(side-0.72));
        float phase = side > .5 ? t*285.0 : UV.y*30.0;
        float stitches = (1.0-smoothstep(.001,.003+aa,abs(seam_dist-.009))) * smoothstep(-0.3,0.18,cos(phase));
        stitches *= 1.0 - smoothstep(.007,.024,aa);
        float folds = smoothstep(0.0,0.045,joint);
        float tooth = sin(uv.x*9.0+cos(uv.y*2.0)) * cos(uv.y*8.0) * visibility.x * visibility.y;
        vec3 backing = vec3(.054,.061,.039) * (1.0+.18*grain);
        vec3 face = mix(vec3(.033,.038,.046),vec3(.017,.019,.022),suede);
        float occlusion = 1.0 - 0.58*smoothstep(.61,1.0,side);
        vec2 fabric = vec2(t*104.0, UV.y*12.0);
        vec2 mask = 1.0-smoothstep(vec2(.2),vec2(.5),fwidth(fabric));
        vec2 warp = cos(TAU*fabric)*mask;
        float fibre = 0.17*warp.x+0.14*warp.y+tooth*.13;
        ALBEDO = mix(backing,face,pad) * (0.50+0.50*folds) * (1.0+fibre) * occlusion;
        ALBEDO *= 1.0-0.38*exp(-abs(seam_dist)*270.0);
        ALBEDO += vec3(.078,.071,.057)*stitches*pad + vec3(.022)*piping;
        ROUGHNESS = mix(.87,.58,pad) + .15*suede;
    }
    RIM = 0.09 + sleeve * 0.08;
    RIM_TINT = 0.75;
}
