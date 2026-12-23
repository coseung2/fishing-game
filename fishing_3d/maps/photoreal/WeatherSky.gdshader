shader_type sky;
// renderer: forward_plus
// The place's photographed sky, taken through the day and the weather by
// WeatherLook.gd: dimmed and tinted by the hour, closed over by a cloud deck,
// lit at the horizon where the sun goes down, with stars when it is clear.
uniform sampler2D pano : filter_linear, hint_default_black;
#include "SkyWeather.gdshaderinc"

void sky() {
	COLOR = weathered(texture(pano, SKY_COORDS).rgb * energy, EYEDIR, AT_CUBEMAP_PASS);
}
