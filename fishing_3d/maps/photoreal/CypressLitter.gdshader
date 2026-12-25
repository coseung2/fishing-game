shader_type spatial;
// renderer: forward_plus
// Bayou summer litter: soaked, faded brown leaves in overlapping layers under
// the cypress, not bright yellow confetti. Vertex colour: r open sky, b own.
render_mode cull_disabled, alpha_to_coverage;
global uniform float rain_wet;
global uniform vec3 day_light;
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float soak : hint_range(0., 1.) = 0.62;
varying flat vec2 own;
varying float open;
varying vec3 world_xz;

float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float lhash(vec2 p) { vec3 q=fract(p.xyx*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float lnoise(vec2 p) { vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); return mix(mix(lhash(i),lhash(i+vec2(1.,0.)),f.x),mix(lhash(i+vec2(0.,1.)),lhash(i+vec2(1.,1.)),f.x),f.y); }
float lfbm(vec2 p) { return lnoise(p)*.56+lnoise(p*2.17+7.3)*.29+lnoise(p*4.61-2.1)*.15; }

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 base = MODEL_MATRIX[3].xyz;
	vec3 n = normalize(MODEL_MATRIX[1].xyz);
	// Keep the scanned leaf relief within a few millimetres of the laid ground
	// plane; only the outer ~1 cm of a card may curl up slightly.
	float h = dot(at - base, n);
	float rr = length(VERTEX.xz);
	float edge = smoothstep(.78, .92, rr);
	float flat_h = clamp(h * .25, -.0015, .0035) + edge * .0018;
	at += n * (flat_h - h);
	// GroundPatch lifts its visual soil over the coarse mesh; sit the leaf on
	// that same relief just above it, keeping the pose's slope and lift.
	at.y += ground_lift(at.xz, 3.0) + .0060;
	world_xz = at;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	open = COLOR.r;
	own = vec2(COLOR.b, rand(floor(MODEL_MATRIX[3].xz * 9.0)));
}

void fragment() {
	vec4 c = texture(colour, UV, -0.6);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(colour, 0));
	float pick = fract(own.x + own.y);
	float light = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	// Five litter tones, soaked umber through dry russet and tan: lighter than
	// the wet soil under them, as fallen leaves are, or the floor reads bare.
	// The scan's veins stay as luminance variation.
	vec3 t0=vec3(.066,.046,.030), t1=vec3(.104,.068,.040), t2=vec3(.150,.094,.052), t3=vec3(.196,.132,.076), t4=vec3(.238,.178,.112);
	float ps=fract(pick*5.0); int pi=int(floor(ps));
	vec3 lc=pi==0?mix(t0,t1,fract(ps)):pi==1?mix(t1,t2,fract(ps)):pi==2?mix(t2,t3,fract(ps)):pi==3?mix(t3,t4,fract(ps)):t4;
	if (fract(pick*7.31)<.14) lc=mix(lc,vec3(.170,.072,.032),.85);
	vec3 base=lc*(.70+.95*light);
	base *= mix(0.88,1.10,fract(pick*13.3));
	// Blotched bare patches let a third of the soil show, everywhere alike.
	float blot=lfbm(world_xz.xz*.62+vec2(3.1,1.7));
	float speck=lhash(floor(world_xz.xz*19.0));
	if (blot*.90+speck*.10 < .36) discard;
	float shade = mix(0.76, 1.0, smoothstep(0.25, 0.75, open));
	float wet = clamp(max(rain_wet, soak), 0.0, 1.0);
	// Low shore leaves within ~0.8 m of the lake level are soaked dark.
	float shore = 1.0-smoothstep(0.18,0.86,world_xz.y);
	// Wet sheen patches after rain; the soaked shore edge stays at x.55.
	float sheen=smoothstep(.55,.80,lfbm(world_xz.xz*.85+vec2(8.3,2.1)));
	vec3 wetcol=base*mix(1.0,.86,sheen);
	ALBEDO = wetcol * shade * mix(1.0, 0.90, wet) * mix(1.0, .74, shore);
	// Under the moon pale leaves and dark ones draw together: lit apart as by
	// day they are white specks on black.
	float night = 1.0-smoothstep(.25,.75,dot(day_light,vec3(.333)));
	ALBEDO = mix(ALBEDO, mix(ALBEDO, vec3(.098,.066,.040), .62), night);
	BACKLIGHT = ALBEDO * 0.08;
	AO = shade;
	AO_LIGHT_AFFECT = 0.15;
	ROUGHNESS = mix(mix(0.86, 0.62, wet), 0.30, sheen*.85);
	SPECULAR = 0.045*sheen*(1.0-shore);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.42));
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
