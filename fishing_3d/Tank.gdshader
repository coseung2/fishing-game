shader_type spatial;
render_mode unshaded;
#include "res://Caustics.gdshaderinc"
uniform bool detail=true;
varying vec2 wall;
void vertex(){ wall=VERTEX.xy; }
void fragment(){
	float depth=smoothstep(-2.8,3.2,wall.y);
	ALBEDO=mix(vec3(.018,.071,.108),vec3(.078,.34,.39),depth);
	if(detail){
		float lace=water_light(wall,TIME*.52);
		ALBEDO+=vec3(.044,.12,.13)*lace*depth;
	}
}
