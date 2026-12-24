// Solbaram-only nominal water level is world y=0, independent of mesh pose.
// Width is exactly bounded 0.30..0.70m. The wave/swell is animated around
// this mean level; persistent growth must stay fixed rather than swim.
float harbour_wet_width(vec3 p){
	float a=sin(p.x*.71+p.z*.43);
	float b=sin(p.x*1.61-p.z*1.23+1.4);
	float c=sin(p.x*4.8+p.z*3.7-2.2);
	return .50+.20*(.54*a+.32*b+.14*c);
}
float harbour_wet(vec3 p){
	float top=harbour_wet_width(p);
	return 1.-smoothstep(top-.12,top,p.y);
}
// Biofilm and encrustation beneath the visible wet upper band. The ragged
// colony top remains <= 0.17m above mean water and below every wet width.
float harbour_algae_band(vec3 p){
	float top=.11+.06*sin(p.x*2.3-p.z*1.91);
	return (1.-smoothstep(top-.09,top,p.y))*smoothstep(-2.0,-.65,p.y);
}
float harbour_shell_band(vec3 p){
	float top=.15+.02*sin(p.x*1.53+p.z*2.81);
	return (1.-smoothstep(top-.07,top,p.y))*smoothstep(-.72,-.25,p.y);
}
// Triplanar irregular scattered 15-35mm shell cap mask; no billboard or
// geometry placement. Suppress subpixel grains at far range to avoid aliasing.
float harbour_shell_dots(vec3 p,vec3 n){
	vec3 q=p*26.;
	vec3 f=fract(q)-.5;
	vec3 w=pow(abs(n),vec3(4.));w/=max(dot(w,vec3(1.)),.0001);
	float m=dot(vec3(1.-smoothstep(.14,.37,length(f.yz)),1.-smoothstep(.14,.37,length(f.xz)),1.-smoothstep(.14,.37,length(f.xy))),w);
	return m*(1.-smoothstep(.016,.045,length(fwidth(p))));
}
