shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Vertex-colored mineral, painted sheet, joinery and hardware; not for glazing.
// World-space pattern, scaled in metres. Works with geometry merged into a batch.
// No screen reads, no texture uploads, no second render pass.
global uniform vec3 day_light;
uniform float metal_mix : hint_range(0., 1.) = 0.15;
uniform float wall_mix : hint_range(0., 1.) = 0.0;
// Village walls only: spray texture, hairline cracks, sill damp and soil splash inside 12 m.
uniform float near_detail : hint_range(0., 1.) = 0.0;
varying vec3 wp;
varying vec3 wn;
float h3(vec3 p) {
	p = fract(p * vec3(.1031, .1030, .0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float val(vec3 p) {
	vec3 c = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(mix(h3(c),h3(c+vec3(1,0,0)),f.x),
				   mix(h3(c+vec3(0,1,0)),h3(c+vec3(1,1,0)),f.x),f.y),
			   mix(mix(h3(c+vec3(0,0,1)),h3(c+vec3(1,0,1)),f.x),
				   mix(h3(c+vec3(0,1,1)),h3(c+vec3(1,1,1)),f.x),f.y),f.z);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 n = normalize(wn);
	float fp = max(length(dFdx(wp)), length(dFdy(wp)));
	float near_mask = 1.0-smoothstep(.006,.045,fp);
	float broad = val(wp*.73+vec3(4.8,9.2,1.7));
	float streak = val(wp*vec3(3.1,.30,2.9)+vec3(2.,11.,5.));
	float grain = val(wp*27.0+vec3(1.,.6,13.));
	float salt = smoothstep(.63,.86,streak+.08*(broad-.5))*(1.0-abs(n.y));
	float tone = .90 + .15*broad + (grain-.5)*.075*near_mask;
	// The harbour's sun is strong: at their painted values the walls burnt out
	// beside the front row (HarbourPlaster.gdshader keeps to the same half).
	// COLOR.a == 0 carries painted roof colours already in linear albedo; other
	// finishes keep their dark mineral vertex values and need the sun lift.
	float roof_paint = 1.0 - step(.05,COLOR.a);
	vec3 finish = max(COLOR.rgb,vec3(.008)) * tone * mix(mix(.34,.56,broad), 1.0, roof_paint);
	finish *= mix(1.0, .40, wall_mix);
	// Rain draws dirt down the upright faces and leaves moss at the joints.
	float upright = 1.0-smoothstep(.35,.75,abs(n.y));
	float tongue = val(vec3(wp.x*2.3,wp.y*.22,wp.z*2.3)+17.)*.65 + val(vec3(wp.x*6.7,wp.y*.5,wp.z*6.7)+5.)*.35;
	finish *= mix(vec3(1.),vec3(.40,.39,.34),smoothstep(.42,.72,tongue)*upright*.80);
	finish = mix(finish,finish*vec3(.62,.70,.48),smoothstep(.55,.75,val(wp*vec3(1.1,1.6,1.1)+41.))*upright*.55);
	float night = 1.0 - smoothstep(.22,.70,dot(day_light,vec3(.333333)));
	vec3 albedo = mix(finish, mix(finish*vec3(.80,.80,.74),vec3(.12,.122,.11),.12),salt*.37);
	// The hill walls should not glow pale blue under moonlit ambient.
	albedo *= mix(1.0, .38, night*wall_mix);
	ALBEDO = albedo;
	// Selected room backs carry alpha .25 (warm bulb) or .75 (cool fluorescent).
	// The transparent glass is separate. About one window in three is lit.
	float warm = 1.0 - step(.05,abs(COLOR.a-.25));
	float cool = 1.0 - step(.05,abs(COLOR.a-.75));
	if (UV2.y > .51) {
        // ray is world-space metres from surface to that one room's actual source.
        vec3 ray = vec3(UV, UV2.x);
        float r2 = dot(ray, ray);
        float cosine = max(0.0, dot(n, ray * inversesqrt(max(r2, .00001))));
        float attenuation = .103 / (.050 + r2);
        bool source = UV2.y > 2.50;
        bool is_cool = abs(UV2.y-2.) < .3 || abs(UV2.y-4.) < .3;
        // One tone per house: warm bulbs range from amber to soft white, cool
        // tubes from white to greenish or bluish, and a few lit rooms stay off.
        // Snap world position to 1.5 cm before taking the house cell so tiny
        // interpolation drift never flips the hash inside one house.
        vec3 wpq = floor(wp * 64.0 + .5) / 64.0;
        vec3 tone_cell = floor(wpq / vec3(10.0, 13.0, 10.0));
        float th1 = h3(tone_cell + vec3(17.3, 5.1, 9.7));
        float th2 = fract(th1 * 7.37 + .19);
        vec3 lamp = is_cool ? vec3(.73,.85,1.0) : vec3(1.,.59,.29);
        if (is_cool) {
            lamp = mix(vec3(.78,.88,1.0), vec3(.62,.78,1.0), th1);
            lamp = mix(lamp, vec3(.84,1.0,.92), step(.72, th1));
        } else {
            lamp = mix(vec3(1.0,.73,.44), vec3(1.0,.50,.23), th1);
            lamp = mix(lamp, vec3(1.0,.85,.60), step(.70, th1));
        }
        float gain = mix(.62, 1.55, th2);
        if (th2 < .10) gain = .035;
        vec3 receiver = (.065 + .75*sqrt(max(COLOR.rgb,vec3(.006)))) * attenuation * (.065+.935*cosine);
        EMISSION = lamp * (source ? vec3(2.40) : receiver) * night * gain;
    } else {
        // Legacy homes (no lamp marker at all) still get their original fallback.
        // Snap world position to 1.5 cm before taking the house cell so tiny
        // interpolation drift never flips the hash inside one house.
        vec3 wpq = floor(wp * 64.0 + .5) / 64.0;
        vec3 tone_cell = floor(wpq / vec3(10.0, 13.0, 10.0));
        float th1 = h3(tone_cell + vec3(17.3, 5.1, 9.7));
        float th2 = fract(th1 * 7.37 + .19);
        vec3 warm_tone = mix(vec3(.95,.68,.42), vec3(1.0,.83,.58), th1);
        vec3 cool_tone = mix(vec3(.74,.87,1.0), vec3(.84,1.0,.93), th1);
        float gain = th2 < .10 ? .035 : mix(.68, 1.45, th2);
        EMISSION = (warm_tone*warm + cool_tone*cool)*night*.55*gain;
    }
	ROUGHNESS = clamp(.77 + (streak-.5)*.17 + near_mask*(grain-.5)*.08 - metal_mix*.23,.39,.95);
	METALLIC = metal_mix*(.70+.26*broad);
	SPECULAR = .32 + .19*metal_mix;
	// Metric finite differences: subtle grazing highlights; near mask prevents distant shimmer.
	float gx = val((wp+vec3(.009,0.,0.))*27.+vec3(1.,.6,13.))-grain;
	float gy = val((wp+vec3(0.,.009,0.))*27.+vec3(1.,.6,13.))-grain;
	float gz = val((wp+vec3(0.,0.,.009))*27.+vec3(1.,.6,13.))-grain;
	vec3 grad = vec3(gx,gy,gz);
	vec3 perturbed = normalize(n - (grad - n*dot(n,grad))*.135*near_mask);
	NORMAL = normalize((VIEW_MATRIX * vec4(perturbed,0.)).xyz);
}
