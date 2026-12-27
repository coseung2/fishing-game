shader_type spatial;
render_mode cull_back,depth_draw_never;
uniform sampler2D fields : filter_linear_mipmap, repeat_disable;
uniform sampler2D encoded_normals : filter_linear_mipmap, repeat_disable;
uniform vec2 tile_origin=vec2(0.);
uniform vec2 basin_center_m=vec2(0.,-.10);
uniform vec2 basin_radii_m=vec2(.073,.067);
uniform float surface_depth_m=.123;
const float SPAN=.56;
const float MAXD=.151;
instance uniform float fit_lift=.0064;
varying float carrier_y;
varying vec3 ex;
varying vec3 ey;
varying vec3 ez;
#include "pit_intersect.gdshaderinc"
void vertex() {
 VERTEX.y+=fit_lift;carrier_y=VERTEX.y;
 ex=normalize(MODELVIEW_MATRIX[0].xyz);ey=normalize(MODELVIEW_MATRIX[1].xyz);ez=normalize(MODELVIEW_MATRIX[2].xyz);
}
void fragment(){
 vec3 dir_obj=normalize(vec3(dot(VIEW,ex),dot(VIEW,ey),dot(VIEW,ez)));
 if(dir_obj.y<.08)discard;
 vec2 slope=-dir_obj.xz/max(dir_obj.y,.08)/SPAN;
 // Project from the actual raised proxy back to the original local ground before testing depth.
 vec2 mouth=UV+slope*carrier_y;
 float top=hgt(mouth,0.);
 if(top>=-.0007)discard;
 vec2 hit=mouth+slope*surface_depth_m;
 vec2 wm=(hit-.5)*SPAN;
 vec2 e=(wm-basin_center_m)/basin_radii_m;
 float r=length(e)+.043*sin(5.8*e.y+2.2*e.x)+.038*cos(4.2*e.x-2.3*e.y);
 // Check cheap aperture, shape and floor first; the expensive test runs only on pool pixels.
 if(r>=1. || hgt(hit,0.)>=-surface_depth_m+.0001)discard;
 float floor_depth=first_contact(mouth,slope);
 if(floor_depth<=surface_depth_m+.00025)discard; // wall or fallen lump in front, never a floating disk
 float shallow=clamp((floor_depth-surface_depth_m)*36.,0.,1.);
 ALBEDO=mix(vec3(.029,.026,.022),vec3(.020,.023,.022),shallow);
 ROUGHNESS=mix(.38,.27,shallow);
 METALLIC=0.; SPECULAR=.24;
 vec3 n=normalize(vec3(.007*sin(41.*wm.y+13.*wm.x),1.,.010*cos(39.*wm.x-9.*wm.y)));
 NORMAL=normalize(n.x*ex+n.y*ey+n.z*ez);
 float edge=(1.-smoothstep(.91,1.,r))*smoothstep(.00025,.0025,floor_depth-surface_depth_m);
 ALPHA=(.24+.54*shallow)*edge;
}
