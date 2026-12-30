shader_type spatial;
// renderer: forward_plus
// A sea bird (SeaBirds.gd). UV.x runs out along the wing, UV.y marks what is
// wing. INSTANCE_CUSTOM: how hard it is beating, its own place in the beat,
// how far its wings are folded, and how far off it is (1: a dark silhouette).
render_mode cull_disabled, fog_disabled;
// Shearwaters are a fish-school signal even in distant haze.
#include "res://maps/photoreal/SeaBirdBody.gdshaderinc"
