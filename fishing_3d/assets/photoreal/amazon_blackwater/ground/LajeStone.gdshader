shader_type spatial;
// renderer: forward_plus
render_mode cull_back;
global uniform float rain_wet;
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
uniform sampler2D face_colour:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D face_normal:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D face_arm:filter_linear_mipmap_anisotropic,repeat_enable;
uniform float dry_specular:hint_range(.05,.10)=.072;
uniform bool pebble=false;
uniform float mirror_level=0.;
varying vec3 wp;
varying vec3 wn;
varying float crest;
void vertex(){
    vec3 origin=MODEL_MATRIX[3].xyz;
    vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    float base=ground_base(p.xz);
    float body=p.y-origin.y;
    float in_water=1.-smoothstep(mirror_level-.20,mirror_level+.035,base);
    // Cap what can be walked across. There is no false 20cm invisible step.
    float cap=mix(.065,.19,in_water);
    float over=(body>0. && !pebble) ? cap*(1.-exp(-body/cap)) : body;
    float rise=ground_lift(p.xz,3.7);
    p.y=base+over+rise;
    wp=p;crest=body;
    vec4 shape=textureLod(ground_shape,ground_uv(p.xz),0.);
    vec3 orig=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    // Inverse-transpose of the bounded vertical relief, then the terrain
    // shear. Dry shelf tops stay matte and flat; worn sidewalls remain legible.
    if (body>0. && !pebble) orig.y/=max(.06,exp(-body/cap));
    wn=normalize(orig+orig.y*vec3(shape.b,0.,shape.a));
    VERTEX=(inverse(MODEL_MATRIX)*vec4(wp,1.)).xyz;
    NORMAL=normalize(inverse(MODEL_NORMAL_MATRIX)*wn);
}
vec3 tex3(sampler2D tex,vec3 p,vec3 w){
    return texture(tex,p.zy).rgb*w.x+texture(tex,p.xz).rgb*w.y+texture(tex,p.xy).rgb*w.z;
}
void fragment(){
    if(CAMERA_POSITION_WORLD.y<mirror_level && wp.y<mirror_level) discard;
    vec3 n0=normalize(wn);vec3 tri=pow(abs(n0),vec3(4.));tri/=max(dot(tri,vec3(1.)),.001);
    vec3 p=wp*(pebble?1.9:.50);
    vec3 col=tex3(face_colour,p,tri),arm=tex3(face_arm,p,tri);
    vec3 sx=texture(face_normal,p.zy).xyz*2.-1.;
    vec3 sy=texture(face_normal,p.xz).xyz*2.-1.;
    vec3 sz=texture(face_normal,p.xy).xyz*2.-1.;
    vec3 perturb=tri.x*vec3(0.,-sx.y,sx.x)+tri.y*vec3(sy.x,0.,-sy.y)+tri.z*vec3(sz.x,-sz.y,0.);
    float value=dot(col,vec3(.24,.62,.14));
    float oxidised=clamp((1.-n0.y)*.47+(1.-COLOR.g)*.38+COLOR.b*.16,0.,1.);
    vec3 pale=mix(vec3(value),col,.24)*vec3(1.44,1.40,1.36)+vec3(.11,.10,.094);
    vec3 rusty=col*vec3(1.29,.91,.75)+vec3(.035,.020,.011);
    vec3 rock=pebble ? COLOR.rgb*(.66+1.4*value) : mix(pale,rusty,oxidised)*(.89+.19*COLOR.r);
    float wet_top=mirror_level+.07+.045*sin(wp.x*1.19+wp.z*.71)+.036*(arm.r-.5);
    float wet=max(1.-smoothstep(wet_top-.11,wet_top+.07,wp.y),rain_wet*.81);
    ALBEDO=rock*mix(vec3(1.),vec3(.50,.42,.36),wet);
    NORMAL=normalize((VIEW_MATRIX*vec4(normalize(n0+perturb*mix(.64,.34,wet)),0.)).xyz);
    AO=mix(.49,1.,arm.r)*(pebble?1.:mix(.77,1.,COLOR.g));
    ROUGHNESS=mix(clamp(.50+.45*arm.g,.67,.96),.35+.12*arm.g,wet);
    SPECULAR=mix(dry_specular,.263,wet); AO_LIGHT_AFFECT=.27;
}
