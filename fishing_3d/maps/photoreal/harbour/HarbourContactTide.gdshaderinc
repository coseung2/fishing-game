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
// Barnacles of 8 to 30 mm: each cell of a jittered grid has one, or none, off
// its middle and of its own size, and they crowd in some places and leave
// others bare. Too small to be drawn they are left out.
float harbour_cap_hash(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float harbour_caps(vec2 p){
	vec2 i=floor(p),f=fract(p);
	float m=0.;
	for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
		vec2 c=i+vec2(float(x),float(y));
		float here=harbour_cap_hash(c+17.);
		if(here>.62)continue;
		vec2 to=vec2(float(x),float(y))+vec2(harbour_cap_hash(c),harbour_cap_hash(c+5.3))-f;
		float r=mix(.16,.52,harbour_cap_hash(c+9.1));
		m=max(m,(1.-smoothstep(r*.55,r,length(to)))*mix(.45,1.,harbour_cap_hash(c+3.7)));
	}
	return m;
}
// `foot` is length(fwidth(p)), taken by the caller outside any branch; past
// .034 the dots are gone.
float harbour_shell_dots(vec3 p,vec3 n,float foot){
	vec3 w=pow(abs(n),vec3(4.));w/=max(dot(w,vec3(1.)),.0001);
	vec3 q=p*31.;
	float m=dot(vec3(harbour_caps(q.yz),harbour_caps(q.xz+40.),harbour_caps(q.xy+80.)),w);
	float crowd=sin(p.x*3.1+p.z*1.7)*sin(p.z*4.3-p.x*2.2+p.y*5.)*.5+.5;
	return m*smoothstep(.35,.75,crowd)*(1.-smoothstep(.012,.034,foot));
}
