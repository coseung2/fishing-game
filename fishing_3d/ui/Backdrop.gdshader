shader_type canvas_item;
// What is behind a page: the game itself, out of focus and dimmed.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.045, 0.055, 0.06, 1.0);
uniform float dim : hint_range(0.0, 1.0) = 0.66;
uniform float blur : hint_range(0.0, 7.0) = 4.6;
void fragment() {
    vec2 step_uv = SCREEN_PIXEL_SIZE * exp2(blur) * 0.75;
    vec3 seen = vec3(0.0);
    float all = 0.0;
    for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
        float w = exp(-float(x * x + y * y) * 0.32);
        seen += textureLod(screen, SCREEN_UV + vec2(float(x), float(y)) * step_uv, blur).rgb * w;
        all += w;
    }
    seen /= all;
    // A little of its colour goes, so the panes and the pictures stand out.
    seen = mix(vec3(dot(seen, vec3(0.299, 0.587, 0.114))), seen, 0.62);
    COLOR = vec4(mix(seen, tint.rgb, dim), 1.0);
}
