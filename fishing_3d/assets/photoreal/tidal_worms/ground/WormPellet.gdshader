shader_type spatial;
// Wet mud pellets scattered round a crab hole. Linear albedo and low specular
// so they stay damp pellets, not blue beads.
render_mode cull_disabled;
uniform vec3 mud_linear = vec3(0.058, 0.050, 0.041);
uniform float roughness = 0.50;
uniform float wet_sheen = 0.10;

void fragment() {
	ALBEDO = mud_linear;
	ROUGHNESS = roughness;
	SPECULAR = wet_sheen;
	METALLIC = 0.0;
}
