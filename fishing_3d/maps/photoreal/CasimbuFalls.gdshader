shader_type spatial;
// renderer: forward_plus
// Curved triangular stream strips are draped onto the exact rock geometry.
// UV.y is downstream distance in metres, UV2.x the local width in metres.
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
global uniform vec3 day_light;

float hash(vec2 p) {
	vec3 q=fract(p.xyx*.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise_value(vec2 x) {
	vec2 i=floor(x), f=fract(x);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
float fbm(vec2 p) {
	float v=0.,a=.5;
	for(int i=0;i<4;i++){v+=a*noise_value(p);p=p*2.03+17.1;a*=.5;}
	return v;
}
void fragment() {
	float x=(UV.x-.5)*UV2.x;
	float s=UV.y;
	float t=TIME;
	float bend=.10*noise_value(vec2(x*6.,s*2.-t*1.1));
	float filament=fbm(vec2((x+bend)*21.+UV2.y*7.,s*3.-t*4.4));
	float bubbles=fbm(vec2(x*39.+UV2.y,s*17.-t*8.2));
	float toe=smoothstep(2.75,3.9,s)*(1.-smoothstep(4.35,4.8,s));
	float froth=smoothstep(.44,.84,filament*.83+bubbles*.41+toe*.21);
	float sides=smoothstep(0.,.11,UV.x)*(1.-smoothstep(.87,1.,UV.x));
	float ends=smoothstep(0.,.48,s)*(1.-smoothstep(4.05,4.8,s));
	vec3 water=vec3(.095,.21,.19);
	vec3 foam=vec3(.79,.86,.82);
	ALBEDO=mix(water,foam,froth);
	ROUGHNESS=mix(.14,.68,froth);
	SPECULAR=mix(.38,.12,froth);
	EMISSION=foam*froth*day_light*.09;
	ALPHA=sides*ends*mix(.38,.91,froth);
}
