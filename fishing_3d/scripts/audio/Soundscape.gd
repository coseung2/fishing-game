extends RefCounted
## How the hour and the weather shift the three ambience beds (birds, wind,
## shore), in decibels added to each place's own levels (MapBase.ambience()).
##
## The day and clear weather add nothing, so an outing at the default hour
## sounds exactly as before. Birds sing loudest at dawn, thin out at dusk and
## fall nearly silent at night; rain hushes them and raises the wind and the
## water, clouds lift the wind a little, and fog muffles everything. The beds
## already ease toward their levels, so a change of hour or weather fades in.

const LAYERS := ["birds", "wind", "shore"]
const TIME := {
	"dawn": {"birds": 3.0, "wind": -1.0, "shore": 0.0},
	"day": {"birds": 0.0, "wind": 0.0, "shore": 0.0},
	"dusk": {"birds": -4.0, "wind": -1.0, "shore": 0.0},
	"night": {"birds": -24.0, "wind": -2.0, "shore": 1.0},
}
const WEATHER := {
	"clear": {"birds": 0.0, "wind": 0.0, "shore": 0.0},
	"overcast": {"birds": -2.0, "wind": 2.0, "shore": 0.0},
	"rain": {"birds": -9.0, "wind": 4.0, "shore": 3.0},
	"fog": {"birds": -4.0, "wind": -4.0, "shore": -1.0},
}


## The decibels each bed moves by at this part of the day in this weather.
## An unknown period or weather adds nothing.
static func offsets(period_id: String, weather_id: String) -> Dictionary:
	var by_time: Dictionary = TIME.get(period_id, {})
	var by_weather: Dictionary = WEATHER.get(weather_id, {})
	var out := {}
	for layer in LAYERS:
		out[layer] = float(by_time.get(layer, 0.0)) + float(by_weather.get(layer, 0.0))
	return out
