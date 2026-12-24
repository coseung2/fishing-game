shader_type spatial;
// renderer: forward_plus
render_mode cull_back;
#include "res://maps/Wind.gdshaderinc"
uniform sampler2D fronds : filter_linear_mipmap_anisotropic, repeat_enable;
varying flat float organ;
varying vec2 on_water;

float hash(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + 1.0), f.x), f.y);
}

void vertex() {
	organ = COLOR.a;
	on_water = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;
	// The water surface is still. Only a protruding flower nods in gusts.
	if (organ > .28 && organ < .72) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
		VERTEX.xz += wind_push(wp,TIME,20.) * max(VERTEX.y,0.) * .52;
	}
}

void fragment() {
	vec3 c = COLOR.rgb;
	float rough = .46;
	float spec = .38;
	if (organ > .74 && organ < .90) {
		vec4 f = texture(fronds,UV);
		// Near: resolve gaps between individual floating fronds. Far: the
		// mip chain preserves the same aggregate value instead of boiling.
		float footprint = max(fwidth(UV).x, fwidth(UV).y);
		float opaque = smoothstep(.026,.17,footprint);
		// Wind and wakes tear the carpet into rags; its rim is never a curve.
		float carpet = noise(on_water*2.3)*.5 + noise(on_water*7.9)*.3 + noise(on_water*23.)*.2;
		if (carpet < .46 || f.a < mix(.48,.14,opaque) + .5*(1.-smoothstep(.46,.54,carpet))) discard;
		c *= mix(.55,.86,noise(on_water*4.1+7.));
		c *= (.58 + 1.0*f.b) * mix(1.,.73,opaque);
		vec2 n = f.rg*2.0-1.0;
		NORMAL_MAP = vec3(f.r,f.g,.5+.5*sqrt(max(0.,1.-dot(n,n))));
		NORMAL_MAP_DEPTH = .68;
		rough = .73;
		spec = .21;
	} else if (organ < .27) {
		// Contact sinus to outer rolled rim: veins radiate from the petiole,
		// not across the water in one direction. Filter the minor veins.
		float phase = UV.x*16.0 + .32*sin(UV.y*4.8);
		float dw = max(fwidth(phase),.006);
		float mid = (1.-smoothstep(.018,.036+dw,abs(fract(phase+.5)-.5))) * (1.-smoothstep(.16,.46,dw));
		float edge = smoothstep(.78,1.,UV.y);
		c = c * (.90 + .14*UV.y - .09*edge) + vec3(.014,.024,.005)*mid;
		rough = .35 + .17*mid + .09*edge;
	} else if (organ < .70) {
		float seam = 1.0-smoothstep(.045,.16+fwidth(UV.x),abs(UV.x-.5));
		c *= .93+.08*seam+.035*UV.y;
		BACKLIGHT = c*.19;
		rough = .58;
	} else {
		rough = .64;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
