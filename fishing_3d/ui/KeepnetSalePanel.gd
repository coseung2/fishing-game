extends VBoxContainer
## One line per saleable fish, with stable-key actions. All quotes and the
## aggregate are recomputed by the purse, not cached button prices.
const Kit:=preload("res://ui/Kit.gd")
const Purse:=preload("res://scripts/shop/Purse.gd")
var _rows:=VBoxContainer.new()
var _scroll:=ScrollContainer.new()
var _sum:Label
var _all:Button
var _notice:Label
var _balance_head:HBoxContainer
var _balance_text:Label
var _balance:=Callable()
var _portraits:Node
var _read:=Callable()
var _total:=Callable()
var _sell:=Callable()
var _sell_all:=Callable()
var _busy:=false
var _listed:Array=[]
var _initialized:=false

func _init():
	name=&"KeepnetSalePanel"
	size_flags_vertical=SIZE_EXPAND_FILL
	add_theme_constant_override("separation",8)
	_balance_head=HBoxContainer.new()
	_balance_head.add_theme_constant_override("separation",10)
	add_child(_balance_head)
	var coin:=TextureRect.new()
	coin.texture=Kit.icon("coin")
	coin.custom_minimum_size=Vector2(30,30)
	coin.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_balance_head.add_child(coin)
	_balance_head.add_child(words("가진 돈",16,Kit.CREAM_SOFT))
	_balance_text=words("",26,Kit.CREAM)
	_balance_head.add_child(_balance_text)
	_balance_head.hide()
	_scroll.size_flags_vertical=SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus=true
	add_child(_scroll)
	var inset:=MarginContainer.new()
	inset.size_flags_horizontal=SIZE_EXPAND_FILL
	inset.add_theme_constant_override("margin_right",20)
	_scroll.add_child(inset)
	var center:=CenterContainer.new()
	center.size_flags_horizontal=SIZE_EXPAND_FILL
	inset.add_child(center)
	_rows.custom_minimum_size.x=860
	center.add_child(_rows)
	_scroll.get_v_scroll_bar().value_changed.connect(func(_value:float):_request_visible.call_deferred())
	visibility_changed.connect(func():_request_visible.call_deferred())
	_rows.sort_children.connect(func():_request_visible.call_deferred())
	_scroll.resized.connect(func():_request_visible.call_deferred())
	var foot:=HBoxContainer.new()
	add_child(foot)
	_notice=words("",16,Kit.CREAM_SOFT)
	_notice.size_flags_horizontal=SIZE_EXPAND_FILL
	foot.add_child(_notice)
	_sum=words("",20,Kit.GOLD)
	foot.add_child(_sum)
	_all=button("모두 팔기",_everything)
	foot.add_child(_all)

func configure(rows:Callable,total:Callable,sell:Callable,sell_all:Callable,show_all:=true,pictures:Node=null,balance:=Callable()):
	_read=rows
	_total=total
	_sell=sell
	_sell_all=sell_all
	_balance=balance
	_balance_head.visible=_balance.is_valid()
	if _portraits!=pictures:
		if _portraits!=null and _portraits.ready_for.is_connected(_portrait_ready): _portraits.ready_for.disconnect(_portrait_ready)
		_portraits=pictures
		if _portraits!=null: _portraits.ready_for.connect(_portrait_ready)
	_sum.visible=show_all
	_all.visible=show_all
	_notice.text=""
	refresh()

func words(s:String,px:int,color:Color)->Label:
	var label:=Kit.words(Label.new(),px,color)
	label.text=s
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	return label

func button(s:String,action:Callable)->Button:
	var b:=Button.new()
	b.text=s
	Kit.dress(b,"wood")
	b.add_theme_font_size_override("font_size",17)
	b.pressed.connect(action)
	return b

func refresh():
	if not _read.is_valid(): return
	var listed:Array=_read.call()
	# Opening the shop may query this panel several times before it becomes
	# visible. Build only cheap fixed-height slots, and only if quotes changed.
	if not _initialized or listed!=_listed:
		_initialized=true
		_listed=listed.duplicate(true)
		for child in _rows.get_children():
			_rows.remove_child(child)
			child.queue_free()
		for rec:Dictionary in _listed:
			var line:=HBoxContainer.new()
			line.custom_minimum_size.y=54
			line.add_theme_constant_override("separation",12)
			line.set_meta("sale_record",rec)
			_rows.add_child(line)
		if listed.is_empty(): _rows.add_child(words("팔 물고기가 없어요",18,Kit.CREAM_SOFT))
	_sum.text="합계 "+Purse.won(int(_total.call()))
	if _balance.is_valid(): _balance_text.text=Purse.won(int(_balance.call()))
	_request_visible.call_deferred()
	_all.disabled=listed.is_empty() or _busy

func _build_line(line:HBoxContainer,rec:Dictionary) -> void:
	var picture:=TextureRect.new()
	picture.name=&"SalePortrait"
	picture.custom_minimum_size=Vector2(72,48)
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.mouse_filter=MOUSE_FILTER_IGNORE
	var key:="book:%d:%.1f:%d"%[int(rec.id),float(rec.cm),int(rec.get("appearance_seed",0))]
	picture.set_meta("key",key)
	picture.set_meta("rec",rec.duplicate(true))
	if _portraits!=null: picture.texture=_portraits.picture(key)
	line.add_child(picture)
	var title:=words(str(rec.name),18,Kit.CREAM)
	title.clip_text=true
	title.custom_minimum_size.x=184
	title.size_flags_horizontal=SIZE_EXPAND_FILL
	line.add_child(title)
	var cm:=words("%.1f cm"%float(rec.cm),16,Kit.CREAM_SOFT)
	cm.custom_minimum_size.x=100
	line.add_child(cm)
	var fresh:=words("신선도 %d%%"%Purse.freshness_percent(float(rec.freshness)),16,Kit.CREAM_SOFT)
	fresh.custom_minimum_size.x=118
	line.add_child(fresh)
	var price:=words(Purse.won(int(rec.value)),18,Kit.GOLD)
	price.custom_minimum_size.x=126
	price.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(price)
	var times:=float(rec.get("multiple",1.0))
	var premium:=words("%s배"%String.num(times,1).trim_suffix(".0") if times>1.0 else "",14,Kit.GOLD)
	premium.name=&"PremiumMultiplier"
	premium.custom_minimum_size.x=48
	line.add_child(premium)
	var sold:=button("팔기",_one.bind(str(rec.key)))
	sold.name=&"SellOne"
	sold.accessibility_name="%s %.1f cm %s %s %s 팔기"%[rec.name,rec.cm,fresh.text,price.text,premium.text]
	line.add_child(sold)

# Same portrait service/key as BagPage, but a scrollable market may contain
# hundreds of fish. Ask only for visible rows plus a small margin; headless
# tests preserve empty portrait placeholders just like BagPage.
func _request_visible():
	if not is_visible_in_tree(): return
	# Index the fixed-height slots, not their temporary pre-layout rectangles:
	# every new Control can initially report the same origin before sorting.
	var step:=54.0+float(_rows.get_theme_constant("separation"))
	var height:=minf(_scroll.size.y,get_viewport_rect().size.y)
	if height<=0: return
	var first:=maxi(0,floori(float(_scroll.scroll_vertical)/step)-1)
	var last:=mini(_rows.get_child_count(),ceili((float(_scroll.scroll_vertical)+height)/step)+2)
	for i in range(first,last):
		var row:=_rows.get_child(i)
		if not row.has_meta("sale_record"): continue
		if row.get_child_count()==0: _build_line(row,row.get_meta("sale_record"))
		var picture:=row.get_node_or_null("SalePortrait") as TextureRect
		if picture==null or _portraits==null: continue
		var key:String=picture.get_meta("key")
		var cached:Texture2D=_portraits.picture(key)
		if picture.texture!=cached: picture.texture=cached
		if cached==null: _portraits.want(key,picture.get_meta("rec"))

func _portrait_ready(key:String):
	if not is_visible_in_tree(): return
	for row in _rows.get_children():
		var picture:=row.get_node_or_null("SalePortrait") as TextureRect
		if picture!=null and picture.get_meta("key")==key: picture.texture=_portraits.picture(key)

func _one(key:String):
	if _busy or not is_visible_in_tree():return
	_busy=true
	var result:Dictionary=_sell.call(key)
	_busy=false
	_report(result)
	refresh()

func _everything():
	if _busy or not is_visible_in_tree():return
	_busy=true
	var result:Dictionary=_sell_all.call()
	_busy=false
	_report(result)
	refresh()

func _report(result:Dictionary):
	_notice.text=str(result.get("why",""))
	if _notice.text=="" and int(result.get("count",0))>0:
		_notice.text="%d마리 · +%s"%[int(result.count),Purse.won(int(result.points))]
