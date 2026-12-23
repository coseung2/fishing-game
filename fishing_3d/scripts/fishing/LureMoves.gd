extends RefCounted
## How readily each fish that hunts comes for each way of working a lure, 0 to 1
## (Spinning names the moves). A fish without a row takes them all as ANY does.

const MOVES := ['steady', 'burn', 'stop_go', 'twitch', 'jerk', 'lift_fall', 'pop', 'crawl']
const LIKES := {
	'mid_latitude_bass': [.65, .50, .75, .85, 1.0, .30],
	'mid_latitude_trout_or_salmon': [1.0, .75, .65, .85, .55, .25],
	'largemouth_bass': [.55, .45, .85, .90, 1.0, .75],
	'mandarin_fish': [.30, .12, 1.0, .55, .85, .80],
	'predatory_carp': [.65, 1.0, .55, .45, .90, .15],
	'pale_chub': [1.0, .80, .65, .60, .15, .15],
	'red_piranha': [.70, 1.0, .75, .60, .50, .15],
	'black_piranha': [.65, 1.0, .80, .55, .45, .15],
	'peacock_bass': [.60, .55, .75, 1.0, .85, .35],
	'silver_arowana': [.55, .50, 1.0, .85, .40, .20],
	'payara': [.55, .60, .75, .80, 1.0, .20],
	'aimara': [.55, .65, .85, .70, 1.0, .20],
	'alligator_gar': [.85, .40, .55, 1.0, .30, .25],
	'black_crappie': [1.0, .35, .60, .70, .20, .30],
	'bowfin': [1.0, .45, .85, .55, .30, .25],
	'chain_pickerel': [.65, .50, .75, 1.0, .70, .30],
	'spotted_gar': [1.0, .35, .55, .75, .25, .30],
	'warmouth': [1.0, .40, .60, .70, .20, .30],
	'white_crappie': [1.0, .40, .65, .70, .20, .30],
	'bollak': [1.0, .25, .55, .80, .25, .60],
	'godeungeo': [.75, 1.0, .65, .70, .35, .10],
	'imyeonsueo': [1.0, .70, .60, .55, .30, .20],
	'jeongaengi': [.85, .45, .55, 1.0, .35, .20],
	'jopibollak': [.45, .15, .55, .60, .30, 1.0],
	'kkeokji': [.40, .10, .65, .90, .45, 1.0],
	'sancheoneo': [.75, .40, .85, 1.0, .55, .30],
	'yeolmogeo': [.70, .50, 1.0, .75, .80, .35],
	'eolrukdongsari': [.12, .04, .35, .45, .20, 1.0],
	'bangeo': [.55, .65, .60, .80, 1.0, .25],
	'busiri': [.55, .70, .60, .80, 1.0, .25],
	'chamdarangeo': [.70, 1.0, .55, .65, .50, .10],
	'dotsaechi': [.55, .85, .55, .70, 1.0, .15],
	'gadarangeo': [.70, 1.0, .60, .65, .45, .10],
	'galchi': [.55, .35, 1.0, .60, .90, .15],
	'jaetbangeo': [.50, .65, .55, .75, 1.0, .25],
	'mansaegi': [.65, 1.0, .70, .75, .45, .10],
	'samchi': [.65, 1.0, .60, .70, .40, .10],
	'kkeokjeogi': [.40, .10, .65, .90, .35, 1.0],
	'benjari': [.55, .35, 1.0, .70, .50, .80],
	'beomdom': [.55, .30, .60, .65, .35, 1.0],
	'bulkbari': [.45, .15, .55, .60, .30, 1.0],
	'chamdom': [.60, .30, .70, .75, .45, 1.0],
	'jabari': [.45, .15, .55, .60, .30, 1.0],
	'neungseongeo': [.45, .15, .55, .60, .30, 1.0],
}
const ANY := [.60, .50, .80, .75, .70, .60]


## The last two moves have no column of their own. A lure tapped along on top
## goes to those that like it lively and near the surface, one kept to the
## bottom to those that come for it there; and some look up more than that says.
const LOOKS_UP := {'largemouth_bass': .30, 'silver_arowana': .35, 'peacock_bass': .25, 'chain_pickerel': .15,
	'bowfin': .20, 'pale_chub': .10, 'mid_latitude_trout_or_salmon': .10, 'northern_snakehead': .40, 'mandarin_fish': -.25}

static func _row(species_id: String) -> Array:
	var row: Array = LIKES.get(species_id, ANY).duplicate()
	row.append(clampf(.55 * float(row[3]) + .35 * float(row[1]) + float(LOOKS_UP.get(species_id, 0.0)), .03, 1.0))
	row.append(clampf(.70 * float(row[5]) + .25 * float(row[2]), .03, 1.0))
	return row


static func likes(species_id: String, move: String) -> float:
	var i := MOVES.find(move)
	if i < 0: return .3
	return float(_row(species_id)[i])


## The move a fish comes for best.
static func favourite(species_id: String) -> String:
	var row: Array = LIKES.get(species_id, ANY)
	return MOVES[row.find(row.max())]
