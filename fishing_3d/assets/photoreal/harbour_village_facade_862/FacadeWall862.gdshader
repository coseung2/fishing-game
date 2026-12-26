shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Only the intact-and-repaired hillside plaster. AC, seam metals, roof/glass,
// fieldstone and other maps must keep their original finishes. UV0 is a
// bounded interpolation mask, *not* a generic projected photograph:
// U=.5 intact, high=fresh skim, low=exposed substrate. abs(V-.5) measures
// a short moisture tail from a real sill; invariant under glTF V reflection.
// Original per-lot linear wall paint and source luminance arrive via COLOR.rgb.
global uniform vec3 day_light;
// Default calibrated for the Solbaram wall palette; optional Windows trim.
uniform float plaster_exposure : hint_range(.26,.40) = .32;
varying vec3 fw862_p;
void vertex() {
 fw862_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float fw862_hash(vec3 q) {
 q = fract(q * vec3(.09431,.1031,.12719));
 q += dot(q.yzx, q.zxy + 19.19);
 return fract(q.x * (q.y + q.z));
}
float fw862_noise(vec3 p) {
 vec3 ip = floor(p);
 vec3 f = fract(p); f = f*f*(3.0-2.0*f);
 float a=mix(fw862_hash(ip),fw862_hash(ip+vec3(1.,0.,0.)),f.x);
 float b=mix(fw862_hash(ip+vec3(0.,1.,0.)),fw862_hash(ip+vec3(1.,1.,0.)),f.x);
 float c=mix(fw862_hash(ip+vec3(0.,0.,1.)),fw862_hash(ip+vec3(1.,0.,1.)),f.x);
 float d=mix(fw862_hash(ip+vec3(0.,1.,1.)),fw862_hash(ip+vec3(1.,1.,1.)),f.x);
 return mix(mix(a,b,f.y),mix(c,d,f.y),f.z);
}
void fragment() {
 float film=clamp((UV.x-.5)/.48,-1.,1.);
 float repair=max(0.,film);
 float substrate=max(0.,-film);
 float humid=clamp(abs(UV.y-.5)/.48,0.,1.);
 // Only mm–cm plaster grain and very weak hand-float variation. No world-
 // space metre-sized dirt blobs, universal faux sill bands or projected cracks.
 vec3 p=fw862_p;
 float footprint=max(length(dFdx(p)),length(dFdy(p)));
 float small=1.-smoothstep(.002,.012,footprint);
 float medium=1.-smoothstep(.009,.055,footprint);
 float sand=mix(.5,fw862_noise(p*vec3(186.,141.,182.)+vec3(19.8,2.1,11.3)),small);
 float plaster=mix(.5,fw862_noise(p*31.7+vec3(4.6,9.2,5.8)),medium);
 float float_marks=fw862_noise(p*vec3(4.3,10.1,4.3)+vec3(3.,19.,11.));
 float micro=(sand-.5)*(.075+.085*substrate)+ (plaster-.5)*(.055+.045*substrate);
 float tone=1.+micro+(float_marks-.5)*.028;
 float lightavg=dot(day_light,vec3(.333333));
 float roomnight=1.-smoothstep(.22,.70,lightavg);
 vec3 pigment=max(COLOR.rgb,vec3(.009))*plaster_exposure*tone;
 // Fresh overpaint is a slight chalky/tint shift rather than an outline.
 pigment=mix(pigment,pigment*.72+vec3(dot(pigment,vec3(.2126,.7152,.0722)))*.31,repair*.40);
 pigment=mix(pigment,pigment*vec3(.90,.95,.99),substrate*.63);
 pigment*=mix(vec3(1.),vec3(.87,.88,.87),humid);
 ALBEDO=pigment*mix(1.,.38,roomnight);
 ROUGHNESS=clamp(.87-.105*repair+.052*substrate-.074*humid+(sand-.5)*.07,.65,.98);
 SPECULAR=.28; METALLIC=0.;
 // Finite pixel derivatives of submillimetre grains over *geometric* cracks.
 // Do not use their edges to invent further holes; actual relief already shades.
 float height=(sand-.5)*(.00075+.00053*substrate)+(plaster-.5)*.00075;
 vec3 a=dFdx(VERTEX), b=dFdy(VERTEX);
 vec3 r1=cross(b,NORMAL), r2=cross(NORMAL,a);
 float det=dot(a,r1);
 vec3 g=sign(det)*(r1*dFdx(height)+r2*dFdy(height));
 NORMAL=normalize(max(abs(det),1e-8)*NORMAL-g);
}
