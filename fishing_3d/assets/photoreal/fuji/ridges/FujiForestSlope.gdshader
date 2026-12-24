shader_type spatial;
// renderer: forward_plus
// Low autumn woods viewed across Kawaguchiko. Terrain slope is geometric;
// two rotated samples of the baked grove field add canopy-scale microrelief,
// and the existing CC0 forest-floor scan registers the gaps between stems.
render_mode cull_back, fog_disabled;
global uniform vec3 day_light;
global uniform vec4 far_air;
global uniform float rain_wet;
uniform sampler2D stand : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 haze_colour : source_color = vec4(.64,.72,.78,1.);
varying vec3 wp;
varying vec3 surface_n;
void vertex() {
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	surface_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
	// Do not place the lakebed in front of the underwater mirror camera.
	if (CAMERA_POSITION_WORLD.y < -.025 && wp.y < .02) discard;
	vec2 u=wp.xz/83.;
	const mat2 rot=mat2(vec2(.8,.6),vec2(-.6,.8));
	vec3 stand0=texture(stand,u).rgb;
	vec3 stand1=texture(stand,rot*u*.671+vec2(.27,.53)).rgb;
	// Crown-scale field in two orientations and broad discontinuous
	// copse transitions. No extra alpha surfaces or tree card impostors.
	vec3 stand2=texture(stand,rot*rot*u*2.13+vec2(.63,.11)).rgb;
	float coarse=.57*stand0.b+.28*stand1.b+.15*stand2.b;
	float copse=.5+.5*sin(wp.x*.081+sin(wp.z*.049)*1.8+.55*cos(wp.x*.19-wp.z*.06));
	float opening=clamp(coarse*.86+copse*.14,0.,1.);
	float foliage=mix(.49,1.08,smoothstep(.22,.73,opening));
	float warmth=smoothstep(.25,.76,COLOR.r+.20*(stand1.b-.54));
	float pe=dot(texture(litter,wp.xz*.027 + stand1.rg*.075).rgb,vec3(.24,.62,.14));
	float exposed=mix(.80,1.20,smoothstep(.026,.26,pe));
	// Linear reflectances: conifers remain olive-green rather than black;
	// warmer stands are subdued ochre/red-brown, not a solid orange band.
	vec3 evergreen=vec3(.052,.069,.043);
	vec3 deciduous=mix(vec3(.094,.083,.047), vec3(.146,.093,.050), smoothstep(.42,.80,stand1.b));
	vec3 canopy=mix(evergreen,deciduous,warmth)*exposed*foliage;
	vec3 exposed_floor=mix(vec3(.062,.057,.042),vec3(.12,.11,.084),smoothstep(.03,.23,pe));
	vec3 colour=mix(exposed_floor,canopy,COLOR.b*mix(.74,1.,smoothstep(.22,.65,opening)));
	float shade=mix(.76,1.10,opening);
	vec2 slope=(stand0.rg-.5)*.85 + transpose(rot)*(stand1.rg-.5)*.38;
	float detail=mix(.86,.30,smoothstep(300.,1100.,length(wp.xz)));
	vec3 n=normalize(surface_n + vec3(slope.x,0.,slope.y)*detail*COLOR.b);
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
	float wet=clamp(rain_wet,0.,1.);
	ROUGHNESS=mix(.85 + .10*texture(litter_arm,wp.xz*.027).g,.78,wet);
	SPECULAR=mix(.015,.055,wet);
	// Depth, not altitude alone, separates the low foreground, middle spurs
	// and distant shoulders. Use the same weather/diurnal extinction as Fuji.
	float d=length(wp.xz-CAMERA_POSITION_WORLD.xz);
	float mist=.055+.36*(1.-exp(-max(0.,d-140.)/720.));
	float lost=1.-pow(1.-clamp(far_air.w,0.,.999),clamp(d/650.,.22,1.));
	ALBEDO=colour*shade*(1.-mist)*(1.-lost)*mix(1.,.83,wet);
	EMISSION=mix(haze_colour.rgb*mist*.72*day_light, far_air.rgb, lost);
	AO=mix(.76,.98,opening); AO_LIGHT_AFFECT=.16;
}
