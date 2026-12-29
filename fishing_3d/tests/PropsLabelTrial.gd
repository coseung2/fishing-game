extends SceneTree
## CI: (?m)^PROPS LABEL PASS$
## The warning-sign branch's geometry and lettering stay the same. Deferred
## labels preserve sibling order, and an invalid anchor/parent is harmless.
const Props := preload('res://assets/Props.gd')
const PlaceFont := preload('res://maps/PlaceFont.gd')

class Place extends Node3D:
	var pending: Array[Callable] = []
	func later(put: Callable) -> void:
		if OS.get_thread_caller_id()==OS.get_main_thread_id():
			put.call()
		else:
			pending.append(put)
	func flush() -> void:
		for put in pending:
			put.call()
		pending.clear()
	func build() -> void:
		for item in Props.catalog(self):
			if item.id in ['sign_info','sign_warning']:
				var sign: Node3D=item.make.call()
				sign.name=item.id
				add_child(sign)

var checks:=0
var failures:=0

func ck(value:bool, why:String)->void:
	checks+=1
	if not value:
		failures+=1
		printerr('PROPS LABEL: '+why)

func label(tag:String)->Label3D:
	var l:=Label3D.new()
	l.name=tag
	return l

func child_names(p:Node)->Array[String]:
	var names:Array[String]=[]
	for n in p.get_children():
		names.append(str(n.name))
	return names

func sign_packet(sign:Node)->Array:
	var result:=[]
	for n in sign.get_children():
		if n is Label3D:
			result.append([n.text,n.position,n.font_size,n.pixel_size,n.outline_size,n.modulate,n.width,n.horizontal_alignment,n.font==PlaceFont.warning_bold()])
		elif n is MeshInstance3D:
			var mesh:=n.mesh as Mesh
			var mat:=n.material_override as StandardMaterial3D
			result.append([n.transform,mesh.get_aabb(),mesh.surface_get_arrays(0),mat.albedo_color,mat.roughness,mat.metallic])
	return result

func _initialize()->void:
	run.call_deferred()

func run()->void:
	var b:=PlaceFont.warning_bold()
	ck(b!=null and b==PlaceFont.warning_bold(), 'main font identity')
	ck(b.base_font==PlaceFont.font() and is_equal_approx(b.variation_embolden,.8), 'warning font parameters')
	var prior:=FontVariation.new()
	prior.base_font=PlaceFont.font()
	prior.variation_embolden=.8
	for text in ['위험','물가에\n접근 금지','산빛 저수지','수심 위험, 수영 금지\n배수구 근처 낚시 금지']:
		for size in [96,112,160,216]:
			ck(b.get_string_size(text,HORIZONTAL_ALIGNMENT_CENTER,-1,size)==prior.get_string_size(text,HORIZONTAL_ALIGNMENT_CENTER,-1,size), 'same warning glyph measurement')

	var p:=Node3D.new()
	var a:=Node3D.new()
	a.name='A'
	p.add_child(a)
	var following:=Node3D.new()
	following.name='B'
	p.add_child(following)
	Props.attach_label(p,label('first'),a)
	Props.attach_label(p,label('second'),a)
	ck(child_names(p)==['A','first','second','B'], 'same-anchor FIFO order')
	Props.attach_label(p,label('zero'),null)
	ck(child_names(p)==['zero','A','first','second','B'], 'null-anchor first child')
	var dead:=Node3D.new()
	p.add_child(dead)
	dead.free()
	Props.attach_label(p,label('dead'),dead)
	ck(child_names(p)[-1]=='dead','freed anchor appends')
	var other:=Node3D.new()
	var moved:=Node3D.new()
	p.add_child(moved)
	p.remove_child(moved)
	other.add_child(moved)
	Props.attach_label(p,label('moved'),moved)
	ck(child_names(p)[-1]=='moved','reparented anchor appends')
	Props.attach_label(p,label('not_child'),other)
	ck(child_names(p)[-1]=='not_child','unrelated anchor appends')
	var queued:=Node3D.new()
	p.add_child(queued)
	queued.queue_free()
	Props.attach_label(p,label('queued'),queued)
	ck(child_names(p)[-1]=='queued','queued-for-deletion anchor appends')
	var no_parent:=label('drop')
	var weak:WeakRef=weakref(no_parent)
	Props.attach_label(null,no_parent,null)
	ck(weak.get_ref()==null,'unowned label freed with null parent')
	var dead_parent:=Node3D.new()
	dead_parent.free()
	no_parent=label('drop2')
	weak=weakref(no_parent)
	Props.attach_label(dead_parent,no_parent,null)
	ck(weak.get_ref()==null,'unowned label freed with freed parent')
	var queued_parent:=Node3D.new()
	queued_parent.queue_free()
	no_parent=label('drop3')
	weak=weakref(no_parent)
	Props.attach_label(queued_parent,no_parent,null)
	ck(weak.get_ref()==null,'unowned label freed with queued parent')
	var dead_label:=label('freed')
	dead_label.free()
	var previous:=child_names(p)
	Props.attach_label(p,dead_label,a)
	ck(child_names(p)==previous,'freed label preserves children')
	Props.attach_label(p,null,a)
	ck(child_names(p)==previous,'null label preserves children')
	Props.attach_label(null,p.get_node('first'),null)
	ck(child_names(p)==previous,'already-owned label not discarded')
	p.free()
	other.free()

	var direct:=Place.new()
	direct.build()
	ck(direct.pending.is_empty(),'direct map fixture immediate')
	var standalone_info:Node3D=Props.sign_info()
	var standalone_warning:Node3D=Props.sign_warning()
	ck(sign_packet(direct.get_node('sign_info'))==sign_packet(standalone_info),'catalog vs standalone info')
	ck(sign_packet(direct.get_node('sign_warning'))==sign_packet(standalone_warning),'catalog vs standalone warning')
	var worker:=Place.new()
	var thread:=Thread.new()
	ck(thread.start(worker.build)==OK,'detached builder start')
	thread.wait_to_finish()
	ck(worker.pending.size()==4,'builder queued four labels')
	ck(worker.get_node('sign_info').find_children('*','Label3D',false,false).is_empty(),'builder has no info labels')
	ck(worker.get_node('sign_warning').find_children('*','Label3D',false,false).is_empty(),'builder has no warning labels')
	worker.flush()
	ck(worker.pending.is_empty(),'main flush consumed callbacks')
	for id in ['sign_info','sign_warning']:
		ck(sign_packet(direct.get_node(id))==sign_packet(worker.get_node(id)),'direct/threaded mesh/label packet '+id)
	var warn:=worker.get_node('sign_warning')
	var labels:=warn.find_children('*','Label3D',false,false)
	ck(labels.size()==2,'exact warning label count')
	if labels.size()==2:
		ck(labels[0].text=='위험' and labels[0].font_size==160 and is_equal_approx(labels[0].pixel_size,.001) and labels[0].outline_size==0,'warning title exact')
		ck(labels[1].text=='물가에\n접근 금지' and labels[1].font_size==96 and is_equal_approx(labels[1].pixel_size,.001) and labels[1].outline_size==0,'warning subtitle exact')
		ck(labels[0].font==b and labels[1].font==b,'one main variation shared by sign labels')
	var discarded:=Place.new()
	thread=Thread.new()
	ck(thread.start(discarded.build)==OK,'discard builder start')
	thread.wait_to_finish()
	var ref:WeakRef=weakref(discarded.get_node('sign_warning'))
	discarded.free()
	ck(ref.get_ref()==null,'discarded sign does not retain queued children')
	direct.free()
	worker.free()
	standalone_info.free()
	standalone_warning.free()
	await process_frame
	ck(PlaceFont.warning_bold()==b,'font survives map discard')
	print('PROPS LABEL checks=',checks,' failures=',failures)
	print('PROPS LABEL '+('PASS' if failures==0 else 'FAIL'))
	quit(0 if failures==0 else 1)
