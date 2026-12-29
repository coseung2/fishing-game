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
var _read:=Callable()
var _total:=Callable()
var _sell:=Callable()
var _sell_all:=Callable()
var _busy:=false

func _init():
	name=&"KeepnetSalePanel"
	size_flags_vertical=SIZE_EXPAND_FILL
	add_theme_constant_override("separation",8)
	_scroll.size_flags_vertical=SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus=true
	add_child(_scroll)
	_rows.size_flags_horizontal=SIZE_EXPAND_FILL
	_scroll.add_child(_rows)
	var foot:=HBoxContainer.new()
	add_child(foot)
	_notice=words("",16,Kit.CREAM_SOFT)
	_notice.size_flags_horizontal=SIZE_EXPAND_FILL
	foot.add_child(_notice)
	_sum=words("",20,Kit.GOLD)
	foot.add_child(_sum)
	_all=button("모두 팔기",_everything)
	foot.add_child(_all)

func configure(rows:Callable,total:Callable,sell:Callable,sell_all:Callable,show_all:=true):
	_read=rows
	_total=total
	_sell=sell
	_sell_all=sell_all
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
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var listed:Array=_read.call()
	for rec:Dictionary in listed:
		var line:=HBoxContainer.new()
		line.custom_minimum_size.y=42
		line.add_theme_constant_override("separation",12)
		_rows.add_child(line)
		var title:=words(str(rec.name),18,Kit.CREAM)
		title.size_flags_horizontal=SIZE_EXPAND_FILL
		line.add_child(title)
		var cm:=words("%.1f cm"%float(rec.cm),16,Kit.CREAM_SOFT)
		cm.custom_minimum_size.x=100
		line.add_child(cm)
		var fresh:=words("%d%%"%roundi(float(rec.freshness)*100),16,Kit.CREAM_SOFT)
		fresh.custom_minimum_size.x=72
		line.add_child(fresh)
		var price:=words(Purse.won(int(rec.value)),18,Kit.GOLD)
		price.custom_minimum_size.x=126
		price.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(price)
		var sold:=button("팔기",_one.bind(str(rec.key)))
		sold.name=&"SellOne"
		sold.accessibility_name="%s %.1f cm %s 팔기"%[rec.name,rec.cm,price.text]
		line.add_child(sold)
	if listed.is_empty(): _rows.add_child(words("팔 물고기가 없어요",18,Kit.CREAM_SOFT))
	_sum.text="모두 팔기 합계 "+Purse.won(int(_total.call()))
	_all.disabled=listed.is_empty() or _busy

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
