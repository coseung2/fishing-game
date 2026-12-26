shader_type spatial;
// #887 ordinary quay shops only. No modification to HarbourPlaster or to
// day/night/window state. RGB from the replacement mesh is material metadata,
// not a baked tint: R=.5 sound coat (<.5 cut/chipped; >.5 reclaimed roller pass),
// G=sill-local moisture, B=glazed ceramic vs. dry stippled mineral render.
uniform vec3 paint : source_color = vec3(.73,.72,.66);
uniform vec3 tile_paint : source_color = vec3(.68,.70,.67);
uniform bool use_semantics = true;
varying vec3 wp;
varying vec3 wn;
float hash2(vec2 p) {
 p=fract(p*vec2(.1031,.1030)); p+=dot(p,p.yx+33.33);
 return fract((p.x+p.y)*p.x);
}
float noise2(vec2 p) {
 vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f);
 return mix(mix(hash2(i),hash2(i+vec2(1.,0.)),f.x),
            mix(hash2(i+vec2(0.,1.)),hash2(i+vec2(1.,1.)),f.x),f.y);
}
// A soft, fine aggregate finish. No low-frequency bare-patch threshold,
// noise-contour lines, macro black tongues or alpha card on the facade.
float grain(vec2 q) {
 return noise2(q*118.)*.64 + noise2(q*244.+9.)*.36;
}
void vertex() {
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
 vec3 absn=abs(wn);
 vec2 q=use_semantics ? vec2(UV.x, -UV.y) :
   (absn.y>.7 ? wp.xz : (absn.x>absn.z?wp.zy:wp.xy));
 float footprint=max(length(dFdx(wp)),length(dFdy(wp)));
 float micro=1.-smoothstep(.002,.018,footprint);
 float middle=1.-smoothstep(.035,.13,footprint);
 float substrate=use_semantics ? clamp((.495-COLOR.r)/.445,0.,1.) : 0.;
 float repair=use_semantics ? clamp((COLOR.r-.505)/.445,0.,1.) : 0.;
 float moisture=use_semantics ? clamp(COLOR.g,0.,1.) : 0.;
 float ceramic=use_semantics ? step(.5,COLOR.b) : 0.;
 float n=noise2(q*4.2+vec2(4.2,9.));
 float fine=grain(q);
 // Chalky coating and new roller skim; only local mesh fields can expose
 // substrate or collect sill moisture. No huge dark paint patches.
 vec3 coat=paint*(.63+.075*(n-.5)+.055*(fine-.5)*micro);
 coat=mix(coat,mix(coat,vec3(.31,.29,.26),.34)*.78,substrate);
 coat=mix(coat,coat*1.105,repair);
 coat*=1.-moisture*.15;
 // Ceramic cladding is bonded flush with the original envelope. Grid
 // corresponds 1:1 with the near mesh's actual 3.6mm recessed joints.
 vec2 pitch=vec2(.225,.15);
 vec2 cell=floor(q/pitch);
 vec2 f=fract(q/pitch);
 vec2 edge=min(f,1.-f)*pitch;
 float edge_d=min(edge.x,edge.y);
 float aa=clamp(footprint*.68,.00045,.025);
 float mortar=(1.-smoothstep(max(0.,.0026-aa),.0036+aa,edge_d))*
   (1.-smoothstep(.016,.055,footprint));
 float tile_shift=hash2(cell+13.3)-.5;
 vec3 glaze=mix(tile_paint,paint,.18)*(.85+.13*tile_shift+.034*(n-.5));
 // A thin cream/stone mortar bed; never black and never a running band.
 vec3 grout=mix(glaze*.67,vec3(.32,.34,.31),.30);
 vec3 col=mix(coat,mix(glaze,grout,mortar),ceramic);
 ALBEDO=col;
 ROUGHNESS=mix(.88-.045*repair+.035*substrate,
               mix(.52+.10*tile_shift,.88,mortar),ceramic);
 SPECULAR=mix(.24,.48,ceramic);
 // Millimetre granular stipple, derivative-faded before aliasing.
 // The underlying geometric normal (especially the real V-cut lips) is
 // never replaced by a planar normal.
 const float e=.0027;
 float g=grain(q);
 float du=(grain(q+vec2(e,0.))-g);
 float dv=(grain(q+vec2(0.,e))-g);
 vec3 T=normalize(absn.y>.7 ? vec3(1.,0.,0.) :
                 (absn.x>absn.z?vec3(0.,0.,1.):vec3(1.,0.,0.)));
 vec3 B=normalize(absn.y>.7 ? vec3(0.,0.,1.) : vec3(0.,1.,0.));
 T=normalize(T-wn*dot(wn,T));
 B=normalize(B-wn*dot(wn,B));
 // Geometry-only relief remains on old arrises and real grout. The new
 // finish adds a very weak physically-sized granular micro-normal.
 vec3 bumped=normalize(wn+(T*du+B*dv)*mix(.34,.065,ceramic)*micro*middle);
 NORMAL=normalize((VIEW_MATRIX*vec4(bumped,0.)).xyz);
}
