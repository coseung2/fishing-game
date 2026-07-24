shader_type canvas_item;
render_mode blend_mix;

uniform sampler2D overlay_texture : repeat_enable, filter_nearest;
uniform vec2 overlay_world_scale = vec2(128.0, 128.0);
uniform float overlay_strength = 0.20;
uniform vec2 overlay_scroll_speed = vec2(0.0, 0.0);

void fragment() {
	vec4 base_color = texture(TEXTURE, UV);
	vec2 overlay_uv = FRAGCOORD.xy / overlay_world_scale;
	vec4 overlay_color = texture(overlay_texture, overlay_uv + TIME * overlay_scroll_speed);
	vec4 drift_color = texture(overlay_texture, overlay_uv * 1.37 - TIME * overlay_scroll_speed * 0.55);
	vec4 mixed_overlay = mix(overlay_color, drift_color, 0.35);
	COLOR = mix(base_color, vec4(mixed_overlay.rgb, base_color.a), mixed_overlay.a * overlay_strength);
}
