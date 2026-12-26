shader_type spatial;
// renderer: forward_plus
render_mode cull_back;
global uniform float rain_wet;
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
#include "res://maps/Swell.gdshaderinc"
#include "res://maps/Swash.gdshaderinc"
instance uniform float near_patch=0.;
uniform sampler2D sand_colour:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D sand_normal:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D sand_arm:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D drift_colour:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D mud_colour:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D mud_normal:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D mud_arm:filter_linear_mipmap_anisotropic,repeat_enable;
uniform float mirror_level=0.;
uniform float wet_level=.24;
uniform float wet_breakup=.15;
uniform float wet_gloss=.39;
uniform float wet_edge=.12;
uniform float swash=.015;
uniform float swash_rest=0.;
varying vec3 wp;
float banks(vec2 p) {
    float near_d=p.y-(22.+3.*sin(p.x*.05)+2.*sin(p.x*.13+1.));
    float far_d=(-82.+5.*sin(p.x*.03+.4)+3.*sin(p.x*.11))-p.y;
    return max(max(near_d,far_d),13.-length(vec2((p.x-64.)/1.6,p.y+46.)));
}
void vertex(){
    wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    if (near_patch>0.){
        vec4 shape=textureLod(ground_shape,ground_uv(wp.xz),0.);
        wp.y=ground_base(wp.xz)+.004+ground_lift(wp.xz,near_patch);
        vec2 off=abs(wp.xz-MODEL_MATRIX[3].xz);
        if (near_patch>4.&&max(off.x,off.y)<4.8) wp.y-=.12;
        VERTEX.y=wp.y-MODEL_MATRIX[3].y;
        NORMAL=normalize(vec3(shape.b,1.,shape.a));
        COLOR=textureLod(ground_tint,ground_uv(wp.xz),0.);
    }
    TANGENT=normalize(vec3(1.,-NORMAL.x/max(NORMAL.y,.12),0.));
    BINORMAL=normalize(vec3(0.,NORMAL.z/max(NORMAL.y,.12),-1.));
}
void fragment(){
    if (CAMERA_POSITION_WORLD.y<mirror_level&&wp.y<mirror_level) discard;
    vec2 macro_uv=wp.xz*alt_scale;
    float relief=texture(alt_height,macro_uv).r;
    vec3 drift=texture(drift_colour,macro_uv).rgb;
    vec2 fine_uv=wp.xz*.5+vec2(drift.g*.14,drift.r*.10);
    vec2 mud_uv=wp.xz*main_scale;
    float shore=banks(wp.xz);
    // Flood debris follows a few local back-eddies. It is not a horizontal
    // colour constant painted all round the water. Leave the active bar clean.
    float curl=sin(wp.x*.27+.68*sin(wp.x*.073)+wp.z*.069);
    float tongue=3.1+2.2*relief+curl*.93+.32*sin(wp.x*1.8+wp.z*.76);
    float forest=smoothstep(tongue,tongue+2.8,shore);
    float pockets=smoothstep(.54,.83,relief+.15*curl);
    float stranded=(1.-smoothstep(.04,.49,abs(shore-(1.20+curl*.45+drift.g*1.5))))*pockets;
    float organic=clamp(forest+.38*stranded*(1.-forest),0.,1.);
    vec3 ac=texture(sand_colour,fine_uv).rgb,mc=texture(mud_colour,mud_uv).rgb;
    vec3 sand=(ac*vec3(1.54,1.56,1.58)+vec3(.061,.053,.040))*(.76+.74*dot(drift,vec3(.28,.52,.20)));
    vec3 soil=mc*vec3(1.03,.96,.85)+vec3(.013,.011,.009);
    float foot=texture(ground_feet,wp.xz/feet_width+.5).g;
    float dune=clamp(.94+.12*relief, .93,1.07);
    // The river goes down a hand's breadth at a time and rests: every rest
    // leaves a line of stained sand and fine litter, broken where the bar is
    // trodden or blown over, fainter the longer ago it was.
    float above=wp.y-swash_rest+.030*curl+.050*(relief-.5);
    float rest_at=above/.105+.35*drift.r;
    float rung=abs(fract(rest_at)-.5);
    float line=smoothstep(.36,.485,rung)*smoothstep(.02,.07,above)*(1.-smoothstep(.45,.95,above));
    line*=smoothstep(.36,.62,.5*drift.g+.5*relief+.22*sin(wp.x*.61+floor(rest_at+.5)*2.4))*(1.-organic);
    // Crumbs and stain, not a stroke of paint.
    line*=smoothstep(.12,.50,texture(drift_colour,wp.xz*.83).g+.35*(texture(alt_height,wp.xz*1.9).r-.5));
    // Below the last of them the sand has not dried yet.
    float drying=(1.-smoothstep(.05,.34,above+.05*(drift.b-.5)))*(1.-organic);
    // On the dry bar the wind draws low ripples across the river.
    vec2 blown=vec2(.42,.91);
    float reach=length(wp-CAMERA_POSITION_WORLD);
    float crest=dot(wp.xz,blown)*44.+3.1*relief+2.6*sin(wp.x*.83+wp.z*.31)+1.4*sin(wp.x*2.9-wp.z*1.7);
    float rippled=(1.-organic)*smoothstep(.10,.30,above)*smoothstep(.40,.62,relief+.18*curl)*(1.-smoothstep(5.,13.,reach));
    float shade=(1.-.47*foot*foot)*mix(.83,1.06,clamp(dot(COLOR.rgb,vec3(.22,.66,.12)),0.,1.));
    float top=wet_level*.58+wet_breakup*(.46*curl+.54*(relief-.5));
    float wet=1.-smoothstep(top-wet_edge*.70,top+wet_edge*1.1,wp.y);
    float film=0.;
    if(swash>.001 && abs(wp.y-swash_rest)<.045){
        vec2 last=swash_last(wp.xz,swell_time);
        float now=swash_rest+swash*swash_height(wp.xz,swell_time);
        float last_height=swash_rest+swash*last.x;
        film=(1.-smoothstep(last_height-.003,last_height+.003,wp.y))*smoothstep(now-.002,now+.005,wp.y)*exp(-last.y/SWASH_DRY);
    }
    float damp=max(wet,rain_wet*.85);
    sand*=mix(vec3(1.),vec3(.70,.61,.50),line*.62)*mix(vec3(1.),vec3(.80,.77,.73),drying)*(1.+.055*sin(crest)*rippled);
    // Over the river the eye looks in under closed crowns: no bare lit slope.
    soil*=mix(1.,.40,(1.-smoothstep(-60.,-46.,wp.z))*smoothstep(2.5,9.,shore));
    ALBEDO=mix(sand*dune,soil,organic)*shade*mix(vec3(1.),vec3(.57,.54,.50),damp)*(1.-.12*film);
    vec3 a=mix(texture(sand_arm,fine_uv).rgb,texture(mud_arm,mud_uv).rgb,organic);
    // BC5 stores only x/y; reconstruct z before blending in tangent space.
    vec2 sn=texture(sand_normal,fine_uv).rg*2.-1., mn=texture(mud_normal,mud_uv).rg*2.-1.;
    sn+=vec2(blown.x,-blown.y)*.30*cos(crest)*rippled;
    vec3 ns=vec3(sn,sqrt(max(.001,1.-dot(sn,sn)))),nm=vec3(mn,sqrt(max(.001,1.-dot(mn,mn))));
    NORMAL_MAP=normalize(mix(ns,nm,organic))*.5+.5;
    NORMAL_MAP_DEPTH=mix(mix(.56,.86,organic),.41,damp);
    ROUGHNESS=mix(clamp(.43+.52*a.g,.65,.97),wet_gloss+.12*a.g,damp)*(1.-.13*film);
    SPECULAR=mix(.082,.26,damp)+film*.055;
    AO=mix(.62,1.,a.r)*(1.-.25*foot); AO_LIGHT_AFFECT=.28;
}
