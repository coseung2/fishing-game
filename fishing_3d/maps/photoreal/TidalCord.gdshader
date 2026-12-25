shader_type spatial;
global uniform float rain_wet;
uniform vec4 base_color:source_color=vec4(.18,.24,.19,1);
void fragment(){
	float twist=sin(UV.x*6.283185*3.0-UV.y*650.0);
	float detail=1.0-smoothstep(.08,.6,length(fwidth(UV)*vec2(3.0,105.0)));
	float t=twist*detail;
	ALBEDO=base_color.rgb*COLOR.rgb*(.89+t*.09)*mix(1.0,.75,rain_wet);
	ROUGHNESS=mix(.87+t*.05,.55,rain_wet);
	SPECULAR=.20;
	AO=.94+t*.04;
	NORMAL_MAP=vec3(.5+t*.12,.5-t*.07,1.0);
}
