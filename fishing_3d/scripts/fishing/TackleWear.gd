extends RefCounted
## One installed set per rod slot. Never write to the catch journal.
const PARTS := ['낚싯대','원줄','목줄','바늘','릴 기어','드래그 패드','가이드 링']
const SLOTS := 3
var rows: Array[PackedFloat64Array] = []
var path := ''
var dirty := false
var protected := false
var selected := 0
var shown_slot := -1
var until_ms := 0

func _init() -> void:
	for i in SLOTS:
		var parts:=PackedFloat64Array()
		parts.resize(PARTS.size())
		rows.append(parts)

func load_for(save_path:String) -> void:
	path=save_path+'.tackle-v1.json'
	if not FileAccess.file_exists(path): return
	var json:=JSON.new()
	protected=true
	if json.parse(FileAccess.get_file_as_string(path))!=OK: return
	var data=json.data
	if not data is Dictionary or data.get('version')!=1: return
	var saved=data.get('slots')
	if not saved is Array or saved.size()!=SLOTS: return
	for row in saved:
		if not row is Array or row.size()!=PARTS.size(): return
		for value in row:
			if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(value) or value<0 or value>1: return
	for i in SLOTS: rows[i]=PackedFloat64Array(saved[i])
	protected=false

func flush() -> bool:
	if not dirty: return true
	if protected or path.is_empty(): return false
	var slots:=[]
	for row in rows: slots.append(Array(row))
	var tmp:=path+'.tmp'
	var file:=FileAccess.open(tmp,FileAccess.WRITE)
	if file==null: return false
	file.store_string(JSON.stringify({'version':1,'slots':slots},'',true,true))
	file.flush()
	var ok:=file.get_error()==OK
	file.close()
	if not ok or DirAccess.rename_absolute(tmp,path)!=OK: return false
	dirty=false
	return true

func record(slot:int,parts:PackedFloat64Array) -> void:
	if slot>=0 and slot<SLOTS and rows[slot]!=parts:
		rows[slot]=parts
		dirty=true

func broken(slot:int) -> String:
	if slot<0: return ''
	var i:=rows[slot].find(1.0)
	return PARTS[i] if i>=0 else ''

func showing(slot:int) -> bool:
	return slot>=0 and shown_slot==slot and Time.get_ticks_msec()<until_ms

func inspect_slot(slot:int) -> void:
	if showing(slot): selected=(selected+1)%PARTS.size()
	else:
		selected=0
		for i in PARTS.size():
			if rows[slot][i]>rows[slot][selected]: selected=i
	shown_slot=slot
	until_ms=Time.get_ticks_msec()+8000

func service(slot:int,replace:bool) -> String:
	if not showing(slot): return ''
	until_ms=Time.get_ticks_msec()+8000
	var old:=rows[slot][selected]
	if protected: return '내구도 파일을 읽지 못해 원본을 보호하고 있어요'
	if old==0: return '이미 새 부품이에요'
	if not replace and (old>=1 or selected in [1,2,3]): return '이 부품은 교체만 가능해요 · Y'
	var was_dirty:=dirty
	rows[slot][selected]=0.0 if replace else old*.25
	dirty=true
	if not flush():
		rows[slot][selected]=old
		dirty=was_dirty
		return '저장 실패 · 정비를 취소했어요'
	return PARTS[selected]+(' 교체 완료' if replace else ' 수리 완료')

func description(slot:int) -> String:
	var lines:=PackedStringArray(['%d번 채비   ·   남은 내구도'%(slot+1)])
	for i in PARTS.size():
		var wear:=rows[slot][i]
		var label: String='교체 필요' if wear>=1 else '%.1f%%'%maxf(.1,100*(1.-wear))
		lines.append('%s %s   %s'%['▶' if i==selected else '　',PARTS[i],label])
	lines.append('U 다음   P 수리   Y 교체')
	return '\n'.join(lines)
