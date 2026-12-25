extends SceneTree
## Boot scene -> Lake -> normal map travel -> safe player entry. Headless:
## prime the shipped prefetch slot with a scanned world so its 3D asset graph
## (not a dummy graphics frame) is requested. No game or save-file code changes.
const ID:='cypress_bayou'
var count:=0
var bad:=0
func ck(ok:bool,why:String)->void:
	count+=1
	if not ok:bad+=1;printerr('FAIL: ',why)
func _initialize()->void:call_deferred('run')
func run()->void:
	var legacy:='';for x:String in OS.get_cmdline_user_args():
		if x.begins_with('--legacy='):legacy=x.trim_prefix('--legacy=')
	if legacy!='':
		var tree_script:=load('res://maps/photoreal/CypressTrees.gd') as GDScript
		tree_script.source_code=FileAccess.get_file_as_string(legacy);ck(tree_script.reload()==OK,'load fixed legacy implementation for comparison')
	var boot_path:=str(ProjectSettings.get_setting('application/run/main_scene'))
	var main:=load(boot_path) as PackedScene
	if main==null:ck(false,'Boot scene');quit(1);return
	var boot:=main.instantiate();root.add_child(boot)
	var g:Node
	for f in 100:
		await process_frame
		g=current_scene
		if g!=null and g.has_method('travel'):break
	if g==null or not g.has_method('travel'):ck(false,'Boot -> Lake failed');quit(1);return
	ck(g.get('screen')=='intro','original title screen')
	var w:Node3D=load('res://maps/MapCatalog.gd').create(ID)
	w.set('scanned',true)
	g.set('_ahead',w);g.set('_ahead_id',ID);ck(g.get('_ahead_work')==null,'prefetch slot available')
	ck(g.call('travel',ID),'first party Lake.travel call')
	ck(g.get('w')==w and w.is_inside_tree() and w.get('_made'),'arrived inside actual game')
	g.call('start_from_title',false)
	for f in 8:await physics_frame
	ck(g.get('screen')=='play','play screen reached')
	var num:Dictionary={};var roles:Dictionary={}
	for n:Node in w.get_children():
		if not n is MultiMeshInstance3D or not n.has_meta('cypress_pass'):continue
		var label:=str(n.get_meta('cypress_pass'))
		if label.begins_with('knee_'):continue
		var split:=label.split('_');var role:=str(split[-1]);var k:=label.trim_suffix('_'+role)
		if legacy=='' and not '_root' in label:continue
		if not roles.has(k):roles[k]=[]
		if not role in roles[k]:roles[k].append(role)
		if role=='l0':num[k]=int(num.get(k,0))+(n as MultiMeshInstance3D).multimesh.instance_count
	var trees:=0;for k:String in num:trees+=num[k];ck(roles[k].size()==6,'six mesh passes '+k)
	ck(num.size()==(3 if legacy!='' else 9) and trees==1104,'expected families and intact tree population in game world')
	var p:Node3D=g.get('p');ck((p.position as Vector3).distance_to(w.call('spawn').position)<2.,'playable approach')
	print('CYPRESS_TRAVEL_SMOKE ',JSON.stringify({'checks':count,'failures':bad,'screen':g.get('screen'),'map':g.get('map_id'),'eye':p.position,'trees':trees,'all_forms':num,'bake_parts':w.get('bake').parts.size(),'method':'real Boot -> Lake.travel -> play; scanned world supplied through prefetch slot, no hardware frame'}))
	boot.queue_free();g.queue_free()
	for k in 3:await process_frame
	quit(1 if bad else 0)
