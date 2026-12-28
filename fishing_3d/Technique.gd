extends RefCounted
# A fish changes its pull; the angler controls lateral pressure, rod lift and spool slip.
const Temperament := preload("res://scripts/fishing/Temperament.gd")
## Shares of the reel rate kept when winding through a side, run or dive the
## fish is not answered for: starting from 7 (assisted) -> 1.5, same ratio below.
const WRONG_REEL_SHARE := 1.5 / 7.0
var move=''
var side=0.0
var lift=0.0
var brake=false
var winding:=false
var grip:=0.0
var force=0.0
var window=0.0
var reserve=100.0
var stored=0.0
var offset=0.0
var dive=0.0
var flash=0.0
## Something was just done well; whoever sounds it (Lake) takes it back.
var praised:=false
## The line this pump stored is coming in and has been praised.
var _pumped:=false
var responses=0
var recovery=false
var temperament={}
var step=0
var rng=RandomNumberGenerator.new()
var heading=1
var matched=0.0
var _forgiving=false
var _recent: Array[String]=[]
# Big or rare: 1, trophy: 2, stacked up to 3. Only sustained mistakes
# erode the tension assist; releasing the reel or matching lets it recover.
var pressure:=0
var strain:=0.0
var endurance:=0.0
var remaining:=0.0
var starting_distance:=0.0
func begin(species,perfect,weight_kg:=0.0,forgiving:=false):
	rng.seed=randi()
	heading=1 if rng.randf()>.5 else -1
	temperament=Temperament.of(species,weight_kg)
	_forgiving=forgiving
	_recent.clear()
	step=0
	reserve=62.0 if species.difficulty<20 else 100.0
	if weight_kg>0.0:
		reserve*=clampf(sqrt(weight_kg/0.5),0.2,1.0)
	if perfect:
		reserve-=12
		praise()
	next_move()
func praise():
	praised=true
	flash=1.05
func _drive()->float:
	return float(temperament.get('endurance',0.5))
func _whip()->float:
	return float(temperament.get('turn_rate',0.5))
func _rest_window(after_hit:=false)->float:
	var durations:Dictionary=temperament.get('durations',{})
	if not durations.has('rest'):
		return 1.85 if after_hit else 1.5
	var span:Vector2=durations.rest
	var weights:Dictionary=temperament.get('weights',{})
	# A fish that tends to rest takes more of its rest range, still inside it.
	var reach:float=clampf(0.35+float(weights.get('rest',0.16))*3.0,0.35,1.0)
	var high:float=span.y if after_hit else span.x+(span.y-span.x)*reach
	return rng.randf_range(span.x,maxf(span.x,high))
func _pick_move()->String:
	var weights:Dictionary=temperament.get('weights',{'run':0.34,'side':0.33,'dive':0.33})
	var run:=float(weights.get('run',0.34))
	var side:=float(weights.get('side',0.33))
	var dive:=float(weights.get('dive',0.33))
	if str(temperament.get('personality',''))=='unpredictable':
		# The same shares over time, but each pull lands where it will.
		run*=0.35+rng.randf()*1.3
		side*=0.35+rng.randf()*1.3
		dive*=0.35+rng.randf()*1.3
	var banned:=''
	if _recent.size()>=2 and _recent[-1]==_recent[-2]:
		banned=_recent[-1]
	var choices: Array[String]=['side','run','dive']
	var total:=0.0
	for action in choices:
		if action==banned: continue
		total+=run if action=='run' else (side if action=='side' else dive)
	var roll:=rng.randf()*total
	for action in choices:
		if action==banned: continue
		var weight:=run if action=='run' else (side if action=='side' else dive)
		roll-=weight
		if roll<0.0: return action
	for action in choices:
		if action!=banned: return action
	return 'side'
func next_move():
	move=_pick_move()
	_recent.append(move)
	if _recent.size()>2: _recent.pop_front()
	step+=1
	if move=='side': heading=-heading
	matched=0
	var durations:Dictionary=temperament.get('durations',{})
	var span:Vector2=durations.get(move,Vector2(2.15,2.75))
	window=rng.randf_range(span.x,span.y)
	recovery=false
func resolve_pull(dt,state,held,assisted,steer,raise_rod,slip,line_delta=0.0):
	flash=maxf(0,flash-dt)
	window-=dt
	if window<=0:
		if recovery and reserve>0: next_move()
		else:
			move='rest'
			recovery=true
			window=_rest_window()
	side=move_toward(side,steer,dt*(3.2+2.0*_whip()))
	var old_lift=lift
	lift=move_toward(lift,1.0 if raise_rod else 0.0,dt*2.5)
	brake=slip
	force=clampf(reserve/85.0,.0,1.)
	var correct=false
	# A pump takes the load first. Keep LMB held to wind on the downstroke.
	var reel=held and not slip
	winding=reel
	grip=move_toward(grip,1.0 if reel else 0.0,dt*7.5)
	var load=0.0
	var lost=0.0
	var gain=0.0
	var drive:=_drive()
	match move:
		'side':
			correct=side*heading<-.58 and not slip and not raise_rod
			if not correct:
				lost=6.0+maxf(0,side*heading)*5
				load=9.0
		'run':
			correct=slip and not raise_rod
			lost=1.5*(0.8+0.4*drive) if correct else 11.0*(0.75+0.5*drive)
			load=-31 if correct else 19
		'dive':
			correct=lift>.65 and not slip
			load=3 if correct else 13
			lost=0 if correct else 8
	if correct and not recovery:
		matched+=dt
		reserve-=32*dt
		if matched>=.48:
			responses+=1
			reserve-=12
			state.tension=maxf(24,state.tension-19)
			praise()
			move='rest'
			window=_rest_window(true)
			recovery=true
	else: matched=maxf(0,matched-dt*2)
	# Raising under load stores line only during a dive or a lull. Lower and reel to collect it.
	if raise_rod and not reel and not slip and move in ['dive','rest'] and state.tension>16:
		stored=minf(7,stored+dt*10*lift)
		_pumped=false
	elif reel and stored>0:
		gain=minf(stored/dt,19)
		if stored>=4:
			flash=1.05
			# Once a pump, though its line takes several steps to come in.
			if not _pumped: praise()
			_pumped=true
		stored=maxf(0,stored-gain*dt)
	else: stored=maxf(0,stored-dt*5)
	if slip and move!='run':
		lost+=4
		load-=24
	if pressure>0:
		var forcing: bool = reel and not correct and not recovery and reserve>0
		strain=clampf(strain+dt*(1.0 if forcing else -2.0),0.0,2.7)
		if forcing:
			lost+=pressure*1.8
			load+=pressure*6.0
	if reel and endurance<=0:
		var reel_rate:float=7.0 if assisted else 3.0
		# Winding through a side, run or dive that asks for another reply barely
		# tires the fish. A recovering fish and a matched move keep the old rate;
		# the first fish stays forgiving, and endurance has its own work table.
		if not _forgiving and move in ['side','run','dive'] and not recovery and not correct:
			reel_rate*=WRONG_REEL_SHARE
		reserve-=dt*reel_rate/(1.0+pressure*.18)
	if endurance>0:
		if starting_distance==0: starting_distance=state.distance
		var work:=0.0
		if state.tension>=24 and state.tension<=95:
			if correct: work=1.4
			elif reel: work=1.0 if recovery else 0.45
		remaining=maxf(0.0,remaining-work*dt)
		reserve=100.0*remaining/endurance
		state.endurance_floor=starting_distance*0.8*remaining/endurance
	reserve=maxf(0,reserve)
	if reserve<=0: move='rest'; recovery=true
	offset=move_toward(offset,heading*2.8*force if move=='side' else 0.0,dt*2.4)
	dive=move_toward(dive,force if move=='dive' else 0.0,dt*1.6)
	state.distance=maxf(.05,state.distance+(lost*force-gain)*dt)
	# Apply displacement once, not per second or repeatedly while held.
	var stroke=15.0*(lift-old_lift)+12.0*line_delta
	state.tension=clampf(state.tension+stroke+(load-(0 if reel else 15))*dt,0,FightModel.TOP_TENSION)
	if assisted and (held or correct or raise_rod):
		# The assisted drag pays line out progressively instead of pinning
		# every fish against an unconditional 78. Runs load it; slackening
		# or winding a spent fish slowly lets it recover.
		var limit:float=minf(float(state.get('whole',106.4)),106.4)
		var action_pull:float=0.0 if recovery else (.26 if move=='run' else (.17 if move=='dive' else .10))
		var give:float=limit*(.26+.12*force+action_pull*force+(.07 if reel else 0.0))
		# Drag does not magically back off as the leader frays. Pulling an
		# outmatched fish on that rig still carries its weight between runs.
		if reel and state.get('scars',false): give+=minf(26.0,float(state.get('fray',0.0))*3.1)*(.55+.45*force)
		give+=maxf(0.0,strain-.65)*(10.0+pressure*4.0)
		var excess:=maxf(0.0,float(state.tension)-give)
		var eased:=excess*(1.0-exp(-dt*2.6))
		state.tension=maxf(0.0,state.tension-eased)
		state.distance+=eased*.045
	return reel
