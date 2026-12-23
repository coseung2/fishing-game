extends RefCounted
## One installed set per rod slot. Never write to the catch journal.
const PARTS := ['낚싯대','원줄','목줄','바늘','릴 기어','드래그 패드','가이드 링']
const SLOTS := 3
var rows: Array[PackedFloat64Array] = []
var path := ''
var dirty := false
var protected := false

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

## What is left of a part, 0 to 1.
func left(slot:int,part:int) -> float:
	return 1.0-rows[slot][part] if slot>=0 and slot<SLOTS else 1.0

## Line, leader and hook are only ever changed for new, and so is what is done for.
func mends(slot:int,part:int) -> bool:
	return part not in [1,2,3] and rows[slot][part]>0.0 and rows[slot][part]<1.0

## Mends a part, taking three quarters of its wear away, or puts a new one on.
## What to say of it, or '' for nothing to do.
func service(slot:int,part:int,replace:bool) -> String:
	var old:=rows[slot][part]
	if old==0.0: return '이미 새 부품이에요'
	if not replace and not mends(slot,part): return '이 부품은 교체만 가능해요'
	return (PARTS[part]+(' 교체 완료' if replace else ' 수리 완료')) if _change(slot,[part],0.0 if replace else old*.25) else '저장 실패 · 정비를 취소했어요'

## New parts for everything worn at all.
func renew(slot:int) -> String:
	var worn:=range(PARTS.size()).filter(func(i:int)->bool: return rows[slot][i]>0.0)
	if worn.is_empty(): return '모두 새 부품이에요'
	return '부품 %d개 교체 완료' % worn.size() if _change(slot,worn,0.0) else '저장 실패 · 정비를 취소했어요'

func _change(slot:int,parts:Array,wear:float) -> bool:
	var before:=rows[slot].duplicate()
	var was_dirty:=dirty
	for part:int in parts: rows[slot][part]=wear
	dirty=true
	# A file that could not be read is left as it is, but the rod can still be mended for now.
	if flush() or protected: return true
	rows[slot]=before
	dirty=was_dirty
	return false
