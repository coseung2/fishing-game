shader_type spatial;
// renderer: forward_plus
render_mode cull_back;
global uniform float rain_wet;
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
uniform sampler2D debris:filter_linear_mipmap_anisotropic,repeat_enable;
uniform bool live_sedge=false;
uniform float mirror_level=0.;
varying vec3 wp;
varying float high;
void vertex(){
    vec3 r=MODEL_MATRIX[3].xyz; vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    high=p.y-r.y;
    // Living shoots bend from the rooted base; deposited leaves do not crawl.
    if(live_sedge){
        float h=max(0.,high);float gust=sin(TIME*1.24+r.x*.46+r.z*.31)+.31*sin(TIME*2.0+r.z*.66);
        p.xz+=vec2(-.067,.015)*gust*h*h;
    }
    float y=ground_base(p.xz)+.0035+ground_lift(p.xz,3.0);
    wp=vec3(p.x,y+high,p.z);
    VERTEX=(inverse(MODEL_MATRIX)*vec4(wp,1.)).xyz;
}
void fragment(){
    if(CAMERA_POSITION_WORLD.y<mirror_level&&wp.y<mirror_level)discard;
    float wet=max(rain_wet*.91,1.-smoothstep(mirror_level+.02,mirror_level+.18,wp.y));
    vec3 grain=texture(debris,wp.xz*1.33+UV*.073).rgb;
    float rib=live_sedge?0.:exp(-12.*abs(2.*UV.y-1.))*(.22+.78*sin(clamp(UV.x,0.,1.)*3.14159));
    float veins=live_sedge?0.:pow(max(0.,cos((UV.x*6.5-abs(UV.y*2.-1.)*.65)*6.28318)),10.);
    vec3 leaf=COLOR.rgb*mix(.85,1.12,grain.r)*(1.+rib*.12+veins*.045);
    ALBEDO=leaf*mix(vec3(1.),vec3(.63,.55,.48),wet);
    AO=mix(live_sedge?.58:.74,1.,smoothstep(0.,live_sedge?.09:.008,high))*(.79+.21*grain.r);
    ROUGHNESS=mix(.79+.15*grain.g,.40+.17*grain.g,wet);SPECULAR=mix(.059,.225,wet);
    BACKLIGHT=ALBEDO*(live_sedge?.12:.042);AO_LIGHT_AFFECT=.21;
}
