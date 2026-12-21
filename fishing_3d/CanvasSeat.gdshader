shader_type spatial;
void fragment(){
 float crease=sin(UV.x*28.+3.*sin(UV.y*5.))*smoothstep(.18,.5,abs(UV.y-.5));
 float seam=smoothstep(.466,.48,max(abs(UV.x-.5),abs(UV.y-.5)));
 ALBEDO=mix(vec3(.032,.071,.089),vec3(.12,.16,.15),seam*.55)+.013*crease;
 ROUGHNESS=.84+.09*crease;
 NORMAL_MAP=vec3(.5+.065*crease,.5,1.);
}