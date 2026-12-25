shader_type spatial;
// renderer: forward_plus
// Only duckweed. Same original vegetation pigment/lighting; new micro-scale
// leaf-coverage mask, never a large world-noise perforated slab.
render_mode cull_back;
#include "res://maps/Wind.gdshaderinc"
uniform sampler2D fronds : filter_linear_mipmap_anisotropic, repeat_enable;
varying flat float organ;
varying vec2 on_water;
float hash(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float noise(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
void vertex(){organ=COLOR.a;on_water=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
void fragment(){
    vec3 c=COLOR.rgb;
    if(organ>.74 && organ<.90){
        vec4 f=texture(fronds,UV);
        float footprint=max(fwidth(UV).x,fwidth(UV).y);
        float aggregate=smoothstep(.026,.17,footprint);
        // Preserve measured source effective near coverage: prior macro
        // mask retained .60856 × .30917=.18815 of carrier. This fine-leaf
        // mask retains .18790 of actual atlas pixels instead, not whole
        // 10–40cm patches. Mean selected B .56753 vs old .57061; no tint shift.
        if(f.a<mix(.48,.14,aggregate))discard;
        float leaf_mask=fract(7.*clamp(f.b/max(f.a,.05),0.,1.));
        // Subpixel leaves aggregate with screen-space micro dither, never
        // a pattern of large dark islands. Actual RTX aliasing is a gate.
        float fine=fract(dot(floor(FRAGCOORD.xy),vec2(.75487766,.56984029)));
        if(mix(leaf_mask,fine,aggregate)<mix(.3804,.39144,aggregate))discard;
        c*=mix(.55,.86,noise(on_water*4.1+7.));
        c*=(.58+1.0*f.b)*mix(1.,.73,aggregate);
        vec2 n=f.rg*2.0-1.;NORMAL_MAP=vec3(f.r,f.g,.5+.5*sqrt(max(0.,1.-dot(n,n))));
        NORMAL_MAP_DEPTH=.68;ROUGHNESS=.73;SPECULAR=.21;
    }else{
        // Actual closed oval edge fronds; no alpha/no faux painted gaps.
        ROUGHNESS=.64;SPECULAR=.38;BACKLIGHT=c*.06;
    }
    ALBEDO=c;
}
