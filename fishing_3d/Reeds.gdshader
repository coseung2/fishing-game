shader_type spatial;
render_mode cull_disabled;
uniform bool detail=true;
varying float tip;
void vertex(){
	tip=clamp(VERTEX.y+.5,0.,1.);
	vec3 base=MODEL_MATRIX[3].xyz;
	float phase=base.x*.84+base.z*.48-TIME*1.65;
	if(detail){
		vec3 wind=vec3(.093,0.,.036)*(sin(phase)+.35*sin(phase*2.26))*tip*tip;
		VERTEX+=transpose(mat3(MODEL_MATRIX))*wind;
	}
}
void fragment(){
	ALBEDO=mix(vec3(.20,.23,.095),vec3(.65,.55,.265),tip);
	ROUGHNESS=.85;
}
