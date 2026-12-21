extends Node
signal landed(index:int,length:float)
signal notice(text:String)
var model=preload('res://scripts/fishing/FightModel.gd').new()
var catalog=JSON.parse_string(FileAccess.get_file_as_string('res://catalog.json'))
var state={}
var pool=[0,1,2,3,4]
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
var bait=0
var baits=['worm','shrimp','lure']
var bait_names=['지렁이','새우','루어']
var discovered={}
var base_count=0
var survey=-1
func _init():
	base_count=catalog.size()
	preload('res://FishLibrary.gd').add_research(catalog)
func caught_count():
	var count=0
	for i in discovered:
		if i<base_count: count+=1
	return count
var focus=-1
func at_site(site):
	var result=preload('res://Waters.gd').MAPS[site][4].duplicate()
	for i in range(15,base_count):
		if int(catalog[i].sites[0])==site: result.append(i)
	return result
func objective():
	for i in pool:
		if not discovered.has(i): return i
	return -1
var power=0.0
var initial=0.0
var rod_down=false
var sweep=0.0
var drag_level=5
var last_foot=Vector3.ZERO
var previous_side=0.0
var winding=false

func release_rod():
	rod_down=false
	sweep=0.0
	winding=false

func rod_button(pressed,player,world):
	if not pressed:
		release_rod()
		return
	if phase=='bite':
		var reeling=held
		click(true,player,world)
		held=reeling
	rod_down=phase=='fight'

func sweep_by(dx):
	if rod_down: sweep=clampf(sweep+dx/85.,-1.,1.)

func cancel(msg=''):
	phase='idle'
	release_rod()
	held=false
	if msg!='': notice.emit(msg)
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
		if world.height(target.x,target.z)>-.12 or world.shore(player.position.x,player.position.z)>6 or (absf(target.x)<1.6 and target.z>22.7):
			cancel('물가에서 탁 트인 수면을 향해 던지세요')
			return
		phase='flight'
		timer=0
		bob=start
	elif pressed and phase=='bite':
		phase='fight'
		last_foot=player.position
		previous_side=0.0
		bob=target
		hooked_cm=minf(catalog[index].get('max_cm',999.),randf_range(.74,1.3)*catalog[index].length_cm)
		tech=preload('res://Technique.gd').new()
		tech.begin(catalog[index],timer<=.8)
		initial=(26+power*22) if beginner else (36+power*36)
		state={'fish':catalog[index],'distance':initial,'slack':0.0,'tension':37.0,'stamina':100.0,'fish_depth':.8,'bait_depth':.65}
		timer=0
func tick(dt,player):
	timer+=dt
	if phase in ['flight','wait','bite'] and player.position.distance_to(target)>45.:
		cancel('채비가 너무 멀어 회수했습니다')
		return
	match phase:
		'charge': power=minf(timer/1.35,1)
		'flight':
			var t=minf(timer/.64,1)
			bob=start.lerp(target,t)+Vector3.UP*3.5*sin(t*PI)
			if t>=1:
				phase='wait'
				timer=-randf_range(2.6,5.5)
				var choices=[]
				for i in pool:
					choices.append(i)
					if not discovered.has(i): choices.append(i)
					if baits[bait] in catalog[i].baits:
						for extra in (8 if i==focus else 3): choices.append(i)
				index=survey if survey>=0 else choices.pick_random()
		'wait':
			bob.y=.03+sin(timer*3)*.033
			if timer>=0:
				phase='bite'

		'bite':
			bob.y=-.09+sin(timer*17)*.09
			if timer>(6.0 if beginner else 2.4): cancel('입질을 놓쳤습니다')
		'fight':
			# The fish holds its world position when the angler sidesteps.
			var pos=Vector3(player.position.x,0,player.position.z)
			var point=Vector3(bob.x,0,bob.z)
			var toward=(point-pos).normalized()
			var aim=clampf(player.basis.x.dot(toward)*-3,-1,1)
			var walked=Vector3(last_foot.x,0,last_foot.z).distance_to(point)-pos.distance_to(point)
			last_foot=player.position
			var scale_m=maxf(.1,target.distance_to(start)/initial)
			state.distance=maxf(.05,state.distance-walked/scale_m)
			state.tension=clampf(state.tension-walked*8.,0.,125.)
			var old_distance=state.distance
			var raise_rod=Input.is_physical_key_pressed(KEY_SPACE) or (rod_down and absf(sweep)<.32)
			var slip=Input.is_physical_key_pressed(KEY_SHIFT) or state.tension>67.+drag_level*5.
			var reel=tech.resolve_pull(dt,state,held,beginner,sweep,raise_rod,slip)
			winding=reel
			if absf(tech.side)>.1: aim=-tech.side
			var pitch=clampf(player.eye.rotation.x+tech.lift*.85,-1,1)
			state=model.update_fight_state(state,{'time':timer,'reeling':reel,'rod_aim':aim,'rod_pitch':pitch},{'rod_tier':2,'line_strength':102.0,'line_control':1.0},dt)
			var right=toward.cross(Vector3.UP)
			var side=float(state.fish_side)*.7+tech.offset
			var travel=(state.distance-old_distance)*scale_m
			bob=point+toward*maxf(travel,1.4-pos.distance_to(point))+right*(side-previous_side)
			previous_side=side
			bob.y=.02-.17*tech.dive
			match state.result:
				'caught':
					cancel()
					landed.emit(index,hooked_cm)
				'line_break': cancel('줄이 끊어졌습니다 · 장력이 높아지면 버튼을 놓으세요')
				'slack_lost': cancel('줄이 느슨해져 놓쳤습니다')
