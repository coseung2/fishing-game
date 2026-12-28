extends "res://maps/MapPicker.gd"
## The regular picker requires a catalog row. This isolated scene supplies its
## own one-place card without inserting a public map or using another map's art.
var survey_thumb: ImageTexture

func refresh() -> void:
	if game==null: return
	var m=game.w
	place_name.text="달아항 · 일몰 시범"
	region.text="경남 통영 · 달아항"
	about.text="촬영 지점에서 남쪽으로 약 10m 걸으면 낚시할 수 있어요."
	climate.text="동지 무렵 17:10 KST · 맑음"
	fish.text="해안선: © OpenStreetMap contributors · 지표면: Copernicus DEM GLO-30"
	way.hide()
	hour.text="고정 시각  17:10"
	go.text="이곳에서 낚시하기"
	for control in [prev_card,next_card,back,next,earlier,later]: control.hide()
	if survey_thumb==null and m.geo.valid():
		var img:=Image.create_empty(91,91,false,Image.FORMAT_RGB8)
		for z in 91:
			for x in 91:
				var k:=z*91+x
				var h:=float(m.geo.h[k])
				var tint:=Color("557d86") if h<0.0 else Color("d3c8a5").lerp(Color("426358"),clampf(h/185.0,0,1))
				if absf(float(m.geo.s[k]))<5.0: tint=Color("f3ddad")
				img.set_pixel(x,z,tint)
		var px:=roundi((float(m.geo.meta.spot.x)+450.0)/10)
		var pz:=roundi((float(m.geo.meta.spot.z)+450.0)/10)
		img.fill_rect(Rect2i(px-1,pz-1,3,3),Color("a34c33"))
		survey_thumb=ImageTexture.create_from_image(img)
	_thumb.texture=survey_thumb
