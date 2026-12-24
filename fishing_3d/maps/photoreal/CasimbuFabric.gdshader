shader_type spatial;
global uniform float rain_wet;
uniform vec4 base_color : source_color = vec4(.20,.24,.17,1.0);
uniform vec4 second_color : source_color = vec4(.25,.32,.21,1.0);
uniform float striping = 0.0;
uniform float frequency = 360.0;
uniform float wear = .3;
varying vec3 local;
void vertex() { local=VERTEX; }
void fragment() {
    vec2 uv=UV;
    float band=smoothstep(.40,.52,sin(uv.x*6.283185*6.0));
    vec3 tint=mix(base_color.rgb, second_color.rgb,band*striping);
    float a=sin(uv.x*frequency*6.283185);
    float b=sin(uv.y*frequency*6.283185);
    float fade=1.0-smoothstep(.09,.45,length(fwidth(uv)*frequency));
    float weave=(a*b)*fade;
    float stain=sin(local.x*10.4+sin(local.z*3.4))*sin(local.z*7.1+local.y*3.8);
    ALBEDO=tint*(.91+stain*wear*.22+weave*.05)*mix(1.0,.73,rain_wet);
    NORMAL_MAP=vec3(.5+a*.075*fade,.5+b*.075*fade,1.0);
    ROUGHNESS=mix(.83+stain*.08+weave*.04,.55,rain_wet);
    AO=.93+.04*weave;
    SPECULAR=.18;
}
