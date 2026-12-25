shader_type spatial;
// renderer: forward_plus
// TidalFlat leaf ONLY. Bare iron, pigmented primer, galvanized keepers and EPDM
// respond differently. No random instance tint or global rust overlay.
render_mode cull_back;
global uniform float rain_wet;
uniform sampler2D scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 coat : source_color = vec4(0.31,0.41,0.40,1.0);
uniform vec4 exposed_primer : source_color = vec4(0.335,0.220,0.162,1.0);
uniform vec4 oxide : source_color = vec4(0.360,0.209,0.118,1.0);
uniform vec4 oxide_deep : source_color = vec4(0.195,0.141,0.109,1.0);
uniform vec4 rail : source_color = vec4(0.392,0.416,0.403,1.0);
uniform vec4 polished : source_color = vec4(0.438,0.459,0.456,1.0);
uniform vec4 epdm : source_color = vec4(0.105,0.124,0.127,1.0);
uniform int finish=0; // 0 painted face/ribs, 1 guide/fasteners, 2 rubber.
varying vec3 plate_position;
varying vec3 fabrication;
float near_y(float h,float y){return abs(h-y);}
void vertex(){
	plate_position=VERTEX-vec3(0.0,1.10,25.62);
	fabrication=COLOR.rgb;
}
void fragment(){
	vec3 p=plate_position;
	// Independently oriented broad-scale scan and close corrosion grain. Both are the
	// place's pre-existing measured CC0 rusty_metal_02; grain does not *locate* damage.
	vec2 uv=UV*0.63+vec2(0.217,0.381);
	vec3 photo=texture(scan,uv).rgb;
	vec3 arm=texture(scan_arm,uv).rgb;
	float coarse=dot(photo,vec3(.25,.53,.22));
	float grit=texture(scan_arm,UV*2.17+vec2(.163,.43)).g;
	float breakup=clamp((coarse-.16)*.95+(grit-.48)*.51,-.32,.42);
	float h=p.y;
	// Measured weld lengths and longitudinal positions exactly match the authored beads.
	float row=near_y(h,.215); float yc=.215; float parity=0.; float half_h=.0785;
	if(near_y(h,.845)<row){row=near_y(h,.845);yc=.845;parity=1.;half_h=.0665;}
	if(near_y(h,1.50)<row){row=near_y(h,1.50);yc=1.50;parity=0.;half_h=.0665;}
	if(near_y(h,2.18)<row){row=near_y(h,2.18);yc=2.18;parity=1.;half_h=.0785;}
	float joint=abs(abs(h-yc)-half_h);
	float step_x=(p.x+2.025-.025*parity)/.645;
	float segment=fract(step_x)*.645;
	float bead_window=smoothstep(-.035,.012,segment)*(1.-smoothstep(.165,.255,segment))*step(-.055,step_x)*step(step_x,6.42);
	float placement=bead_window*(1.-smoothstep(.012,.060,joint))*(1.-smoothstep(.065,.135,abs(p.z+.034)));
	// Narrow gravitational drips below individual beads, two lengths; don't stripe all rows.
	float end_x=abs(segment-(.160+.025*mod(floor(step_x)+parity,3.)));
	float drop=(yc-half_h)-h;
	float tail=smoothstep(-.006,.018,drop)*(1.-smoothstep(.044,.174,drop))*(1.-smoothstep(.008,.030,end_x))*step(.0,step_x)*step(step_x,6.42);
	tail*=1.-smoothstep(.040,.13,abs(p.z+.03));
	// Rust concentrates on severed ends, corners, toe welds, the retainer and the sill.
	// Mean tidal water is BELOW the apron: only the lower narrow splash/retained-silt
	// line is shown, never a painted stripe mid-height on a normally dry gate.
	float bottom=1.-smoothstep(.017,.115+.045*breakup,h);
	float low_mark=1.-smoothstep(.008,.038,abs(h-.082-.018*sin(p.x*3.3)-.032*breakup));
	float boundary=min(min(2.75-abs(p.x),h),2.36-h);
	float cut_edge=1.-smoothstep(.007,.062,max(0.,boundary));
	float rib_nose=(1.-smoothstep(.005,.025,joint)) * smoothstep(.165,.211,-p.z);
	float bolt_tag=clamp(fabrication.r,0.,1.);
	float rub=clamp(fabrication.g,0.,1.);
	float exposure=max(max(placement*.89,tail*.66),max(cut_edge*.76,rib_nose*.42));
	exposure=max(exposure,max(low_mark*.69,bottom*.57));
	exposure=max(exposure,bolt_tag*.84);
	if(finish==1){
		float toe=1.-smoothstep(.025,.078,abs(abs(p.x)-2.49));
		exposure=max(low_mark*.70,max(bolt_tag*.67,toe*.44));
		exposure*=1.-.84*rub;
	}
	// The scan can break up corrosion within a source, never invent a source on clean enamel.
	float contact=smoothstep(.09,.33,exposure);
	float chipped=smoothstep(.35,.69,exposure+breakup)*contact;
	float red=smoothstep(.49,.80,exposure+breakup)*contact;
	float old_paint=clamp(.90+.09*(arm.g-.5)+.13*coarse,.82,1.05);
	vec3 base=(finish==0?coat.rgb:mix(rail.rgb,polished.rgb,rub))*old_paint;
	vec3 corrosion=mix(oxide_deep.rgb,oxide.rgb,clamp(.46+.98*(grit-.38)+.45*coarse,0.,1.));
	float wet=max(bottom*.48,clamp(rain_wet,0.,1.)*.72);
	if(finish==2){
		ALBEDO=epdm.rgb*(.84+.25*grit+.09*coarse)*(1.-wet*.12);
		METALLIC=0.;SPECULAR=.31;ROUGHNESS=clamp(.78+.11*(grit-.5)-wet*.15,.48,.95);
		NORMAL_MAP=texture(scan_normal,UV*2.4).rgb;NORMAL_MAP_DEPTH=.115;
	}else{
		ALBEDO=mix(mix(base,exposed_primer.rgb,chipped*.86),corrosion,red)*(1.-.22*wet);
		METALLIC=mix(finish==0?.105:mix(.55,.84,rub),.045,red);
		ROUGHNESS=clamp(mix(finish==0?.64:mix(.58,.38,rub),.89,red)+.15*(arm.g-.5)-wet*.22,.26,.97);
		SPECULAR=.39;NORMAL_MAP=texture(scan_normal,uv).rgb;NORMAL_MAP_DEPTH=mix(.21,.62,red);
	}
	AO=mix(1.,arm.r,.33);
}

