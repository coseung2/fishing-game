extends RefCounted
## Every fishing place, in the order the destination picker shows them.
## species gives each catalog.json row's relative odds there (the row order
## is the save ID). An empty list keeps the original equal odds.
## catalog.json currently has 160 rows (IDs 0-159); the v1 journal keeps IDs 0-8.
## Catalog rows: 0 송사리 1 잉어 2 메기 3 농어 4 송어/연어 5 붕어 6 쉬리 7 가물치 8 블루길
## ID 10 빙어 (bingeo) also bites at Fuji in ordinary play; Points stays on IDs 0-8.
## 9-33 산빛 저수지 어종, 34-45 아마존 네그루강: 34 레드피라냐 35 블랙피라냐 36 자라키
## 37 탐바키 38 오스카 39 피코크배스 40 실버아로와나 41 레드테일캣피시
## 42 타이거쇼벨노즈 43 파야라 44 아이마라 45 피라루쿠
## 46-57 낙우송 호수: 46 앨리게이터가아 47 블랙크래피 48 블루메기 49 보우핀
## 50 체인피커럴 51 채널메기 52 플랫헤드메기 53 민물드럼 54 레드이어선피시
## 55 점박이가아 56 워마우스 57 화이트크래피
## 58-73 솔바람항 방파제: 58 벵에돔 59 복섬 60 볼락 61 붕장어 62 도루묵 63 감성돔 64 고등어 65 학공치 66 임연수어 67 전갱이 68 조피볼락 69 쥐치 70 쥐노래미 71 망상어 72 노래미 73 용치놀래기
## 74-87 물안개 계곡: 74 버들개 75 대륙종개 76 돌고기 77 둑중개 78 어름치 79 금강모치 80 꺽지 81 미유기 82 참갈겨니 83 버들치 84 새코미꾸리 85 산천어 86 퉁가리 87 열목어
## 88-99 솔개 강굽이: 88 배가사리 89 참종개 90 돌마자 91 동사리 92 얼룩동사리 93 긴몰개 94 자가사리 95 꾸구리 96 밀어 97 갈겨니 98 수수미꾸리 99 왜매치
## 100-115 노을 갯골: 100 뱀장어 101 밴댕이 102 은어 103 가숭어 104 황복 105 황어 106 전어 107 짱뚱어 108 큰가시고기 109 꾹저구 110 말뚝망둥어 111 문절망둑 112 날망둑 113 풀망둑 114 숭어 115 웅어
## 116-131 푸른여 먼바다: 116 방어 117 불볼락 118 부시리 119 참다랑어 120 참조기 121 대구 122 돛새치 123 가다랑어 124 갈치 125 잿방어 126 만새기 127 민어 128 명태 129 눈볼대 130 옥돔 131 삼치
## 132-140 계곡 보호종: 132 부안종개 133 돌상어 134 가는돌고기 135 꺽저기 136 꼬치동자개 137 묵납자루 138 감돌고기 139 새미 140 연준모치
## (133 134 139 140 물안개 계곡, 나머지 솔개 강굽이, 모두 확률 1)
## 141-159 제주 검은여 갯바위: 141 벤자리 142 범돔 143 보리멸 144 붉바리 145 참돔 146 독가시치 147 돌돔 148 개볼락 149 강담돔 150 혹돔 151 자바리 152 자리돔 153 말쥐치 154 미역치 155 능성어 156 놀래기 157 삼세기 158 성대 159 쏨뱅이
## A row past the end of a list does not bite there, so the reservoir names
## its 34 rows: rows added for other places stay out of it.
## The id is never saved, so a place can be added or reordered freely.
## docs/MAP_CATALOG.md describes each place and its planned species.

const DEFAULT := 'sanbit_reservoir'
const SANBIT := [1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1]
const NEGRO := [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	6,3,5,4,4,4,2,2,2,1,1,1]
## Carp, bluegill and largemouth bass from the reservoir rows, then the bayou's own 12.
const CYPRESS := [0,2,0,0,0,0,0,0,4,0,0,0,3,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	0,0,0,0,0,0,0,0,0,0,0,0,
	1,3,2,2,2,4,2,2,4,2,3,3]
## Sea bass and trout from the reservoir rows, then the breakwater's own 16.
const BREAKWATER := [0,0,0,4,2,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	2,2,2,2,2,3,4,3,2,4,3,2,2,3,3,3]
## Shiri from the reservoir rows, then the valley's own 14.
const MIST := [0,0,0,0,0,0,4,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	2,2,4,1,1,3,3,2,4,4,2,3,2,1,
	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,0,0,0,0,1,1]
## Crucian, carp, catfish and six river fish from the reservoir rows, the valley's aucha
## perch (꺽지, row 80), then the bend's own 12.
const SOLGAE := [0,3,2,0,0,4,0,0,0,0,0,0,0,1,1,2,0,0,0,0,3,0,0,0,0,0,2,0,0,2,0,2,0,0,
	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,3,0,0,0,0,0,0,0,
	2,2,2,2,2,2,2,1,1,3,1,2,
	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,0,0,1,1,1,1,0,0]
## Sea bass, black sea bream and halfbeak, then the creek's own 16.
const TIDAL := [0,0,0,2,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,0,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	1,3,1,3,1,2,3,2,1,2,2,4,2,3,4,2]
## Mackerel, jack mackerel and rockfish, then the reef's own 16.
const OFFSHORE := [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,2,0,0,2,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	2,3,2,1,3,1,1,2,3,1,2,1,1,2,2,3]
## Opaleye, black sea bream and wrasse, then the rocky shore's own 19.
const JEJU := [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,3,0,0,0,0,2,0,0,0,0,0,0,0,0,0,2,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	2,2,2,1,2,2,2,3,1,1,1,4,3,1,1,3,1,1,2]
const PLACES := [
	{'id':'sanbit_reservoir','title':'산빛 저수지','region':'한국 산골 저수지','about':'산과 숲에 둘러싸인 잔잔한 저수지.\n물가와 수면, 바닥 어종이 고루 사는 기본 낚시터예요.','script':'res://Reservoir.gd','species':SANBIT},
	{'id':'mist_valley','title':'물안개 계곡','region':'한국 강원도 산간 계곡','about':'폭포와 자갈 여울이 이어지는 산간 계곡.\n물안개가 자주 끼고 맑은 물에 산천어와 쉬리가 살아요.','script':'res://maps/MistValley.gd','species':MIST},
	{'id':'solgae_bend','title':'솔개 강굽이','region':'한국 강원도 산간 개울','about':'굽이굽이 휘도는 맑은 개울.\n여울을 건너 굽이마다 숨은 꺽지와 쏘가리를 루어로 찾아다녀요.','script':'res://maps/SolgaeBend.gd','species':SOLGAE},
	{'id':'estuary_breakwater','title':'솔바람항 방파제','region':'한국 동해 하구 방파제','about':'강이 바다와 만나는 동해 항구의 방파제.\n테트라포드 앞 골과 바깥 바다에 바다 어종이 찾아와요.','script':'res://maps/EstuaryBreakwater.gd','species':BREAKWATER},
	{'id':'cypress_bayou','title':'낙우송 호수','region':'미국 남부 늪지 호수','about':'낙우송과 스패니시 모스가 드리운 남부 늪지 호수.\n낮에는 크래피와 배스가, 밤에는 메기 세 종이 물어요.','script':'res://maps/CypressBayou.gd','species':CYPRESS},
	{'id':'fuji_lake','title':'후지산 호숫가','region':'일본 야마나시 후지오호','about':'후지산을 마주한 가을 호숫가.\n단풍이 비치는 깊은 물에 빙어가 떼 지어 다니고, 송어도 살아요.','script':'res://maps/FujiLake.gd','species':[0,2,0,0,2,2,0,0,2,0,5]},
	{'id':'amazon_blackwater','title':'아마존 네그루강','region':'브라질 아마존 흑수 강','about':'숲이 비치는 검은 물이 흐르는 아마존 강.\n피라냐와 아로와나 같은 열대 어종이 모여요.','script':'res://maps/AmazonBlackwater.gd','species':NEGRO},
	{'id':'casimbu_riffle','title':'카심부 여울','region':'브라질 싱구강 상류','about':'바위 턱을 넘어 맑은 물이 고이는 상류 여울.\n초록빛 소와 흰 모래톱이 어우러진 열대 청류예요.','script':'res://maps/CasimbuRiffle.gd','species':[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,2,0,0,2,0,4,0,1,0,2,1]},
	{'id':'tidal_flat','title':'노을 갯골','region':'한국 서해 갯벌 하구','about':'노을이 내려앉는 서해 갯벌의 갯골.\n물때에 따라 망둑어와 숭어가 오르내려요.','script':'res://maps/TidalFlat.gd','species':TIDAL},
	{'id':'open_sea','title':'푸른여 먼바다','region':'한국 남해 먼바다','about':'남해 먼바다의 암초 위 낚싯배.\n참치와 삼치, 갈치가 노리는 대물터예요.','script':'res://maps/OpenSea.gd','species':OFFSHORE},
	{'id':'jeju_rocks','title':'제주 검은여 갯바위','region':'한국 제주 남쪽 현무암 갯바위','about':'제주 남쪽 현무암 곶의 갯바위.\n물살에 밑밥을 태워 벵에돔을 띄워 낚는 곳이에요.','script':'res://maps/JejuRocks.gd','species':JEJU},
]

static func ids() -> Array:
	return PLACES.map(func(place): return place.id)

static func find(id: String) -> Dictionary:
	for place in PLACES:
		if place.id == id: return place
	return {}

static func index_of(id: String) -> int:
	for i in PLACES.size():
		if PLACES[i].id == id: return i
	return -1

## Builds the place's scene graph. Call add_child to run its _ready.
static func create(id: String, resolved:Script=null) -> Node3D:
	var place := find(id)
	if place.is_empty(): place = find(DEFAULT)
	var script:Script=resolved if resolved!=null else load(place.script) as Script
	var world=script.new()
	world.enable_private_construction_rng()
	world.name = 'Place_' + place.id
	world.place_id = place.id
	return world
