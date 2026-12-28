shader_type sky;
// Angular horizon from the actual DSM outside the playable square. Red is
// elevation in radians, green is line-of-sight range / 15000 m (linear data).
uniform sampler2D profile : repeat_enable, filter_linear;
uniform vec3 to_sun = vec3(-0.869, 0.0147, 0.495);
uniform bool angular_terrain = true;
const float TAU_ = 6.2831853;
void sky() {
	vec3 v = normalize(EYEDIR);
	float elev = asin(clamp(v.y,-1.0,1.0));
	float b = atan(v.x,-v.z)/TAU_;
	vec2 ht = texture(profile,vec2(b+0.5/720.0,0.5)).rg;
	float ang = acos(clamp(dot(v,normalize(to_sun)),-1.0,1.0));
	float warm = 0.3+0.7*pow(max(0.0,dot(normalize(v.xz+vec2(1e-7)),normalize(to_sun.xz))),2.0);
	vec3 haze = mix(vec3(.51,.42,.39), vec3(.99,.425,.145),warm);
	vec3 middle = mix(vec3(.29,.38,.50), vec3(.65,.45,.36),warm);
	vec3 sky_col = mix(haze,middle,smoothstep(-.015,.20,elev));
	sky_col = mix(sky_col,vec3(.14,.26,.44),smoothstep(.07,.9,elev));
	sky_col += vec3(.92,.36,.09)*exp(-ang*9.0) + vec3(3.8,1.26,.31)*(1.0-smoothstep(.0041,.0048,ang));
	float relief = angular_terrain ? 1.0-smoothstep(ht.r-.00038,ht.r+.00038,elev) : 0.0;
	vec3 shore = mix(vec3(.065,.092,.103),haze,.14+.43*clamp(ht.g,0.0,1.0));
	COLOR = mix(sky_col,shore,relief);
}
