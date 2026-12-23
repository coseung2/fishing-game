shader_type spatial;
render_mode cull_disabled;
// Same response to light as Scales.gdshader, for jointed fish with a normal map.
uniform sampler2D skin_tex:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D relief_tex:hint_normal,filter_linear_mipmap_anisotropic,repeat_disable;
uniform float relief=1.;
uniform float gloss=.62;
uniform float roughness=.31;
// Age of the fish: overall light, colour strength, pattern contrast, warm or cool cast.
uniform float light=1.;
uniform float saturation=1.;
uniform float contrast=1.;
uniform vec3 tint=vec3(1.);
// One fish among its kind. The pattern drifts differently on each flank.
uniform vec2 pattern=vec2(0.);
uniform float shift=0.;
uniform float blotch=0.;
uniform float depth_of_mark=0.; // How far markings fade or darken from place to place.
uniform float freckle=0.;
varying float flank;
// Brightness weights, the same as tools/fish/build_fish.py uses for the
// grey image that relief_tex is built from.
const vec3 LUMA=vec3(.3,.59,.11);
uniform float bar_opacity=1.;
uniform float mark_gain=1.;
uniform float spot_opacity=1.;
uniform float bars=0.; // Dark flank blotches carried by some young fish.
// Forward+ only (the web build ignores these): the photographed scales
// standing out so they catch the light one by one, a thin-film sheen on the
// flank, a wet coat, and light through the fins.
uniform float scale_relief=.35;
uniform float iridescence=.5;
uniform float fin=0.; // 1 on the fins: thin, so light from behind shows through.
uniform float fin_glow=.6; // How much light gets through the fin membrane.
uniform float clearcoat=.45; // The body's wet coat.
// Highlights drawn out along the scale rows, head to tail, and how much the
// gloss changes from one scale to the next.
uniform float scale_anisotropy=.35;
uniform float scale_gloss_spread=.3;
// Among others in a tank: 1 in the light, being looked at; -1 in the shade
// beside the one that is; 0 neither.
uniform float regard=0.;
// 1 where the sun and the sky light it (the fight and the catch in the hand).
// The rest, the lamp-lit tanks and the book's plates, give it a light of its own.
uniform float open_air=0.;
uniform float eye=0.; // 1 on the eyes: a hard wet glint.
// Integer arithmetic: a float hash can round differently in neighbouring cells
// on some GPUs and draw a hard edge between them.
float hash(vec2 p){
	uvec2 q=uvec2(ivec2(floor(p+.5))+ivec2(4096));
	uint h=q.x*374761393u+q.y*668265263u;
	h=(h^(h>>13u))*1274126177u;
	return float((h^(h>>16u))&65535u)/65535.;
}
float noise(vec2 p){
	vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.)),f.x),f.y);
}
void vertex(){flank=NORMAL.z;}
void fragment(){
	// Leave the head, the tail root and the back and belly midlines in place.
	float free=(1.-smoothstep(.60,.72,UV.x))*smoothstep(.0,.08,UV.x)*smoothstep(.0,.16,UV.y)*(1.-smoothstep(.84,1.,UV.y));
	float rim=smoothstep(.0,.16,UV.y)*(1.-smoothstep(.84,1.,UV.y));
	vec2 own=pattern+vec2(0.,flank>0.?11.:0.); // Both flanks fade out before they meet.
	vec2 at=vec2(UV.x*5.,UV.y*2.6)+own;
	vec2 skin_uv=UV;
	if(shift>0.)skin_uv+=free*shift*vec2(.085,.11)*vec2(noise(at)-.5,noise(at+19.7)-.5);
	vec4 c=texture(skin_tex,skin_uv);
	if(c.a<.4)discard;
	float photo_tone=dot(c.rgb,LUMA); // Before any marking or colour change.
	if(depth_of_mark>0. || mark_gain!=1.){
		// Compare with the skin colour around each marking, then weaken or
		// deepen the marking itself. The eye, jaw and gill cover stay put.
		vec3 around=max(textureLod(skin_tex,skin_uv,5.).rgb,vec3(.02));
		float patch_=noise(at*vec2(1.15,.95)+31.4)*.7+noise(at*vec2(2.7,2.2)+12.8)*.3;
		float strength=exp((patch_-.5)*3.4*depth_of_mark*mix(.25,1.,free));
		strength*=mix(1.,mark_gain,free);
		c.rgb=around*pow(max(c.rgb,vec3(.004))/around,vec3(strength));
	}
	float tone=dot(c.rgb,LUMA);
	c.rgb=max(vec3(0.),mix(vec3(tone),c.rgb,saturation));
	c.rgb=pow(c.rgb/.22,vec3(contrast))*.22*light*tint;
	if(blotch>0.){
		float cloud=noise(at*vec2(1.7,1.5)+5.3)*.65+noise(at*vec2(4.1,3.4)+2.9)*.35;
		c.rgb*=1.+blotch*rim*(1.-smoothstep(.72,.95,UV.x))*(cloud-.5)*2.6;
	}
	if(freckle>0.){
		vec2 cell=vec2(UV.x*46.,UV.y*21.)+own;
		vec2 home=floor(cell);
		vec2 spot=fract(cell)-.5-.28*vec2(hash(home+31.)-.5,hash(home+86.)-.5);
		float size=.13+.17*hash(home+17.);
		float dot_=step(1.-freckle*.34,hash(home))*(1.-smoothstep(size*.75,size,length(spot)));
		c.rgb=mix(c.rgb,vec3(.035,.035,.03),dot_*.85*spot_opacity*free*(1.-smoothstep(.50,.70,UV.y)));
	}
	if(bars>0.){
		float along=fract(UV.x*bars+(shift>0.?(noise(vec2(UV.x*6.,3.)+own)-.5)*.55:0.));
		float mark=smoothstep(.30,.44,along)*(1.-smoothstep(.62,.76,along));
		mark*=smoothstep(.20,.32,UV.y)*(1.-smoothstep(.55,.68,UV.y))*smoothstep(.04,.10,UV.x)*(1.-smoothstep(.66,.74,UV.x));
		c.rgb=mix(c.rgb,c.rgb*vec3(.30,.36,.46),mark*.8*bar_opacity);
	}
	vec3 relief_n=texture(relief_tex,skin_uv).xyz;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// The scales are in the photo, and so is their relief: relief_tex is
	// built from the photo's own shading. Deepen that relief on the flank so
	// each real scale tilts towards the light on its own, rather than laying
	// a second, regular grid of scales over the photographed ones.
	float body=1.-max(fin,eye);
	float lift=body*free*scale_relief;
	relief_n.xy=clamp(.5+(relief_n.xy-.5)*(1.+2.2*lift),vec2(0.),vec2(1.));
	// One scale against its neighbours: how much lighter or darker it is
	// than the skin around it in the photo, as a ratio so dark and silver
	// fish spread alike. It sets each scale's own gloss and sheen.
	// Fins, eyes, head and midlines have no scales to tell apart.
	float own_plate=.5;
	if(lift>0.){
		float around_tone=max(dot(textureLod(skin_tex,skin_uv,4.).rgb,LUMA),.02);
		own_plate=clamp(.5+.5*(photo_tone/around_tone-1.),0.,1.);
	}
#endif
	NORMAL_MAP=relief_n;
	NORMAL_MAP_DEPTH=relief;
	vec3 n=normalize(NORMAL);
	float glint=pow(max(0.,dot(n,normalize(vec3(.18,.32,.94)))),22.);
	ALBEDO=c.rgb*.65;
	ROUGHNESS=roughness;
	SPECULAR=gloss;
	EMISSION=c.rgb*.47+vec3(.13,.16,.17)*glint*gloss;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// Guanine plates in the scales: a thin film whose colour turns with the
	// viewing angle, strongest at grazing angles and on the silver flank.
	float facing=clamp(dot(n,VIEW),0.,1.);
	float film=fract(facing*1.35+own_plate*.22+UV.y*.4);
	vec3 rainbow=.55+.45*cos(6.28318*(film+vec3(0.,.33,.67)));
	float sheen=iridescence*body*rim*free*pow(1.-facing,1.3)*(.6+.4*own_plate);
	EMISSION+=rainbow*sheen*.22*gloss*light;
	// Mucus: a clear wet layer over body and eye, none on the dry-looking fins.
	// Scale rows run head to tail (UV.x), so the sun's highlight stretches
	// along the fish, and each scale is a touch glossier or duller than its
	// neighbours, so the flank glitters as it turns.
	float on_scales=body*free;
	ANISOTROPY=scale_anisotropy*on_scales;
	ANISOTROPY_FLOW=vec2(1.,0.);
	ROUGHNESS=clamp(roughness*(1.-scale_gloss_spread*on_scales*(own_plate*2.-1.)),.04,1.);
	CLEARCOAT=mix(clearcoat,1.,eye)*(1.-fin);
	CLEARCOAT_ROUGHNESS=mix(.12,.03,eye);
	if(eye>0.)ROUGHNESS=mix(roughness,.06,eye);
	// Fins are a membrane between rays: the sun behind them lights them up.
	BACKLIGHT=c.rgb*fin_glow*fin;
#endif
	if(open_air>0.){
		// Out here its own light is one light too many: it shone like a lamp.
		// The skins are lit photographs, too pale for a second sun.
		ALBEDO=mix(ALBEDO,pow(c.rgb,vec3(1.22))*.50,open_air);
		EMISSION*=1.-.95*open_air;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		// The coat knows nothing of the scales under it: the sun lay across them
		// as one white bar. The wet shows in the skin's own glints instead.
		CLEARCOAT*=1.-open_air*(1.-eye);
		ROUGHNESS=mix(ROUGHNESS,max(ROUGHNESS,.52),open_air*(1.-eye));
		BACKLIGHT*=1.-.55*open_air;
#endif
		SPECULAR*=1.-.78*open_air*(1.-eye);
	}
	if(regard!=0.){
		// Lit from above and in front, or left dim and a little grey.
		float lit=max(regard,0.),shade=max(-regard,0.);
		float up=.5+.5*dot(n,normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz));
		vec3 dim=mix(ALBEDO,vec3(dot(ALBEDO,LUMA)),.35*shade);
		ALBEDO=dim*(1.-.55*shade);
		EMISSION=mix(EMISSION,vec3(dot(EMISSION,LUMA)),.35*shade)*(1.-.62*shade)*(1.+.22*lit)+c.rgb*vec3(1.,.88,.66)*lit*.34*up;
		// A warm edge all round it, and through the thin fins.
		float brim=pow(1.-clamp(dot(n,VIEW),0.,1.),1.8);
		EMISSION+=vec3(1.,.70,.32)*lit*(brim*(1.-fin)*.95+c.rgb*fin*.55);
	}
	// Inside the fish (tools/fish/build_fish.py marks it in UV2): 1 the red
	// combs of the gills, .5 the mouth. UV.x runs from its edge into the dark.
	if(UV2.x>.25){
		float gill=step(.75,UV2.x);
		// Fine combs across, on arches that follow the slit one behind another.
		float stray=noise(UV*vec2(4.,26.)+7.)*9.+noise(UV*vec2(11.,90.))*4.;
		float comb=.80+.20*sin(UV.y*430.+stray)*noise(UV*vec2(6.,34.)+3.);
		float arch=.45+.55*pow(abs(sin(UV.x*9.4+.5)),.7);
		vec3 inner=mix(vec3(.21,.088,.072),mix(vec3(.12,.006,.008),vec3(.29,.024,.022),noise(UV*vec2(5.,30.)))*comb*arch,gill);
		// Shade gathers in it: at both ends of the slit, under the rim, and deep in.
		float ends=smoothstep(.10,.62,UV.y)*smoothstep(0.,.35,1.-UV.y);
		float deep=smoothstep(mix(-.05,.28,gill),mix(.72,.9,gill),UV.x+(noise(UV*vec2(3.,9.))-.5)*.25);
		inner*=mix(1.,.05,deep);
		// At the rim it is skin in shade, not a black line round a shut cover.
		inner=mix(inner,mix(vec3(.13,.085,.06),inner,ends*(.25+.75*smoothstep(0.,.35,UV.x))),gill);
		ALBEDO=inner;
		EMISSION=inner*.35*(1.-open_air);
		NORMAL_MAP_DEPTH=0.;
		ANISOTROPY=0.;
		BACKLIGHT=vec3(0.);
		ROUGHNESS=.6;
		SPECULAR=.12*(1.-deep);
		CLEARCOAT=0.;
		AO=1.-.85*deep;
		AO_LIGHT_AFFECT=.8;
	}
}
