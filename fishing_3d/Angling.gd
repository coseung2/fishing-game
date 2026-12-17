extends Node
signal landed(index:int,length:float)
signal notice(text:String)
const SanbitCatchProfile=preload('res://scripts/data/SanbitCatchProfile.gd')
const SizeClass=preload('res://scripts/data/SizeClass.gd')
var model=preload('res://scripts/fishing/FightModel.gd').new()
var catalog=JSON.parse_string(FileAccess.get_file_as_string('res://catalog.json'))
var state={}
var phase='idle'
var timer=0.0
var target=Vector3.ZERO
var start=Vector3.ZERO
var bob=Vector3.ZERO
var index=0
var hooked_cm=0.0
var tech=preload('res://Technique.gd').new()
var beginner=true
var held=false
# Keep B's last ordinary selection while the separate N option is equipped.
var minnow_equipped:=false
var pulling:=false
var stance:=Vector3.ZERO
var cast_yaw:=0.0
var span_m:=0.0
var hook:=Vector3.ZERO
var line_delta:=0.0
var _last_eye:=Transform3D.IDENTITY
var bait=0
var baits=['worm','shrimp']
var power=0.0
var initial=0.0
# Terrain-to-water estimate for the HUD, not rig depth or a fight input.
var cast_depth_m:=0.0
func release_actions():
	held=false
	pulling=false
	tech.winding=false
	tech.grip=0.0
	line_delta=0.0

func cancel(msg=''):
	phase='idle'
	release_actions()
	cast_depth_m=0.0
	if msg!='': notice.emit(msg)
func pull(pressed:bool,player,world):
	if pressed and phase=='bite':
		click(true,player,world)
		held=false
	pulling=pressed and phase=='fight'

func click(pressed,player,world):
	held=pressed
	if pressed and phase=='idle':
		phase='charge'
		timer=0
		power=0
	elif not pressed and phase=='charge':
		start=player.eye.global_position
		var dir=-player.global_basis.z
		target=start+dir*(14+power*12)
		target.y=0
		var bed_height: float=world.height(target.x,target.z)
		if bed_height>-.12 or world.shore(player.position.x,player.position.z)>6 or (absf(target.x)<1.6 and target.z>22.7):
			cancel('물가에서 탁 트인 수면을 향해 던지세요')
			return
		cast_depth_m=-bed_height
		stance=player.position
		phase='flight'
		timer=0
		bob=start
	elif pressed and phase=='bite':
		var nominal_cm := SanbitCatchProfile.nominal_cm_for(index)
		if nominal_cm<=0 or not catalog is Array or index>=catalog.size() or not catalog[index] is Dictionary or catalog[index].is_empty():
			cancel()
			return
		phase='fight'
		cast_yaw=atan2(start.x-target.x,start.z-target.z)
		hook=target
		if player!=null: _last_eye=player.eye.global_transform
		hooked_cm=SizeClass.length_for(index,randf())
		tech=preload('res://Technique.gd').new()
		tech.begin(catalog[index],timer<=.8)
		initial=(26+power*22) if beginner else (36+power*36)
		state={'fish':catalog[index],'distance':initial,'slack':0.0,'tension':37.0,'stamina':100.0,'fish_depth':.8,'bait_depth':.65}
		timer=0
# Compare the same hook and rod shape under two camera transforms. The tip
# already moves with the walker's accepted step and aim, not key intent.
func _measure_line(dt:float,eye:Transform3D,tip:Vector3):
	var old_tip:=_last_eye*(eye.affine_inverse()*tip)
	line_delta=clampf(tip.distance_to(hook)-old_tip.distance_to(hook),-3.0*dt,3.0*dt)
	_last_eye=eye

func tick(dt,player,tip=null):
	timer+=dt
	match phase:
		'charge': power=minf(timer/1.35,1)
		'flight':
			var t=minf(timer/.64,1)
			bob=start.lerp(target,t)+Vector3.UP*3.5*sin(t*PI)
			if t>=1:
				phase='wait'
				timer=-randf_range(2.6,5.5)
				var choices=[]
				var selected: String='minnow' if minnow_equipped else baits[bait]
				for i in catalog.size():
					choices.append(i)
					if selected in catalog[i].baits: choices.append(i)
				index=choices.pick_random()
		'wait':
			bob.y=.03+sin(timer*3)*.033
			if timer>=0:
				phase='bite'

		'bite':
			bob.y=-.09+sin(timer*17)*.09
			if timer>(6.0 if beginner else 2.4): cancel('입질을 놓쳤습니다')
		'fight':
			var eye:Transform3D=player.eye.global_transform
			_measure_line(dt,eye,tip if tip!=null else eye.origin)
			var right:Vector3=(target-start).cross(Vector3.UP).normalized()
			var line:Vector3=hook-player.position
			line.y=0.0
			var aim=clampf(player.basis.x.dot(line.normalized())*3.0,-1.0,1.0)
			var steer=clampf(-player.basis.z.dot(right)*3.0+(player.position-start).dot(right),-1.0,1.0)
			var lift=pulling or (not player.wait_for_keys and Input.is_physical_key_pressed(KEY_SPACE))
			var yield_line=not lift and ((not held and tech.move=='run') or (not player.wait_for_keys and Input.is_physical_key_pressed(KEY_SHIFT)))
			var reel=tech.resolve_pull(dt,state,held,beginner,steer,lift,yield_line,line_delta)
			var pitch=clampf(player.eye.rotation.x+tech.lift*.85,-1,1)
			state=model.update_fight_state(state,{'time':timer,'reeling':reel,'rod_aim':aim,'rod_pitch':pitch},{'rod_tier':2,'line_strength':102.0,'line_control':1.0},dt)
			# Spool progress is along the fixed cast, never a drag from the player.
			bob=start.lerp(target,clampf(state.distance/initial,.12,1.25))+right*(float(state.fish_side)*.7+tech.offset)
			bob.y=.02-.17*tech.dive
			hook=bob
			match state.result:
				'caught':
					cancel()
					landed.emit(index,hooked_cm)
				'line_break': cancel('줄이 끊어졌습니다 · 장력이 높아지면 버튼을 놓으세요')
				'slack_lost': cancel('줄이 느슨해져 놓쳤습니다')
