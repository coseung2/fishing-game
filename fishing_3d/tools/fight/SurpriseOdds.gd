extends RefCounted
## Diagnostic: condition-matched distribution, without sampling RNG or changing products.
const Bite=preload("res://scripts/fishing/BiteModel.gd")
const Schools=preload("res://scripts/fishing/Schools.gd")
const Size=preload("res://scripts/data/SizeClass.gd")
const Boils=preload("res://scripts/fishing/Boils.gd")
const Purse=preload("res://scripts/shop/Purse.gd")

static func distribution(f, weights:Array, continuous:bool)->Array:
	var mass:Array=weights.duplicate()
	var total:float=0.0
	for w in mass: total+=float(w)
	if not continuous or total<=0.0:
		var pool:Array=Bite.pool(mass)
		if pool.is_empty(): pool=Bite.pool(Bite.odds(f.catalog,f.species_weights,f._cast_bait))
		mass.fill(0.0)
		for i in pool: mass[int(i)]+=1.0
		total=pool.size()
	assert(total>0.0)
	for i in mass.size(): mass[i]=float(mass[i])/total
	return mass

static func about_at(s,row:int,period:String,gate:float)->bool:
	if gate==-1.0: return s.about(row,period)
	if not s.about(row): return false
	if s._of(row,"rarity","common")!="rare": return true
	return s._awake(row,period)>1.0 if gate==-2.0 else s._awake(row,period)>=gate

static func layout(s,period:String,gate:float)->Array:
	var keepers:Array=[]
	keepers.resize(s.stations.size()); keepers.fill(-1)
	var here:Array=s._rows.filter(func(row:int): return about_at(s,row,period,gate))
	if here.is_empty() or s.stations.is_empty(): return []
	var order:Array=here.duplicate()
	var ranks:Dictionary={"rare":0,"uncommon":1,"common":2}
	order.sort_custom(func(a:int,b:int):
		var ra:int=ranks.get(s._of(a,"rarity","common"),2)
		var rb:int=ranks.get(s._of(b,"rarity","common"),2)
		return ra<rb if ra!=rb else a<b)
	var liking:Dictionary={}
	for row:int in here:
		var likes:PackedFloat32Array=[]
		for st:Array in s.stations: likes.append(s._suits(row,st,period))
		liking[row]=likes
	var free:int=s.stations.size()
	var going:int=0
	while free>0 and going<9:
		for row:int in order:
			if free==0: break
			var most:int=Schools.SPREAD.get(s._of(row,"rarity","common"),9)
			if going>=(most if s._awake(row,period)>=.9 else 1): continue
			var best:int=-1
			var how:float=-1.0
			for j in s.stations.size():
				if keepers[j]>=0: continue
				var likes:float=liking[row][j]
				if likes>how: how=likes; best=j
			keepers[best]=row; free-=1
		going+=1
	var out:Array=[]
	for j in s.stations.size():
		var companion:int=-1
		var how:float=-1.0
		for row:int in here:
			if row==keepers[j]: continue
			var likes:float=liking[row][j]*s._awake(row,period)
			if likes>how: how=likes; companion=row
		out.append([keepers[j],companion])
	return out

static func school_share(s,at:Vector3,period:String,gate:float)->Dictionary:
	var here:int=s.station_at(at.x,at.z)
	if here<0: return {}
	var roster:Array=layout(s,period,gate)
	if roster.is_empty(): return {}
	var out:Dictionary={}
	for row:int in s._rows: out[row]=Schools.STRANGER
	for j in s.stations.size():
		if j!=here and (s.stations[j][0] as Vector2).distance_to(s.stations[here][0])<=Schools.NEXT and roster[j][0]>=0: out[roster[j][0]]=Schools.NEIGHBOUR
	if roster[here][1]>=0: out[roster[here][1]]=Schools.COMPANION
	if roster[here][0]>=0: out[roster[here][0]]=Schools.KEEPER
	return out

static func adjusted(f,src:Array,gate:float,away:float,rare_mul:float,period:String)->Array:
	var out:Array=src.duplicate()
	for i in out.size():
		if f.catalog[i].get("rarity","common")!="rare" or float(out[i])<=0.0: continue
		if f._spot_place=="sanbit_reservoir":
			var pull:float=f.home.pull(str(f.catalog[i].species_id)) if f.home!=null else 1.0
			if pull<=1.0:
				var old:float=1.0 if f.schools.about(i,period) else Schools.AWAY
				var next:float=1.0 if about_at(f.schools,i,period,gate) else away
				out[i]=float(out[i])*next/old
		out[i]*=rare_mul
	return out

static func snapshot(f,gate:float=-1.0,away:float=0.05,rare_mul:float=1.0)->Dictionary:
	var period:String=str(f.bite_conditions.get("time","day"))
	var bait:String=f._cast_bait
	var rig:String=f._cast_rig
	var san:bool=f._spot_place=="sanbit_reservoir"
	var source:Array=f._species_odds(bait,rig,true)
	var continuous:bool=not f._hook_condition(rig).is_empty() or f._is_told(bait,rig)
	var free_bait:String="" if f._is_told(bait,rig) else bait
	var original:Dictionary=f._bite_traits.duplicate(true)
	var baseline_school:Dictionary=f.schools.shares(f.target.x,f.target.z,period)
	if san and not baseline_school.is_empty():
		assert(school_share(f.schools,f.target,period,-1.0)==baseline_school)
		if gate!=-1.0:
			var new_share:Dictionary=school_share(f.schools,f.target,period,gate)
			for i in new_share:
				var id:String=str(f.catalog[i].species_id)
				f._bite_traits[id]["school"]={"here":new_share[i]}
	var weights:Array=adjusted(f,f._species_odds(bait,rig,true),gate,away,rare_mul,period)
	var free:Array=adjusted(f,f._species_odds(free_bait,rig,false),gate,away,rare_mul,period)
	f._bite_traits=original
	var mass:Array=distribution(f,weights,continuous)
	var total:float=0.0
	var unconstrained:float=0.0
	for w in weights: total+=float(w)
	for w in free: unconstrained+=float(w)
	var suit:float=clampf(total/unconstrained,0.0,1.0) if continuous and unconstrained>0.0 and total>0.0 else 1.0
	return {"source_weights":source,"weights":weights,"mass":mass,"continuous":continuous,"suits":suit,"wait_mult":1.0+f.HOOK_WAIT*(1.0-suit)}

static func summarize(f,mass:Array,outside_rows:Array,n:int=64)->Dictionary:
	var out:Dictionary={"rare":0.0,"outside":0.0,"trophy":0.0,"big":0.0,"fish_union":0.0,"gross_quote_points":0.0,"small_half_points":0.0}
	var was:int=f.index
	for row in mass.size():
		var share:float=float(mass[row])
		if share<=0.0: continue
		f.index=row
		var twice:bool=f._size_reward()
		var rare:bool=f.catalog[row].get("rarity","common")=="rare"
		var outsider:bool=row in outside_rows
		if rare: out.rare+=share
		if outsider: out.outside+=share
		for j in n:
			var roll:float=(float(j)+.5)/float(n)
			var cm:float=Size.length_for(row,sqrt(roll) if twice else roll)
			if f.boils!=null: cm=Boils.grown(str(f.catalog[row].species_id),cm,f.spot_conditions)
			var grade:int=Size.of(row,cm)
			var p:float=share/float(n)
			if grade==Size.TROPHY: out.trophy+=p
			if grade>=Size.BIG: out.big+=p
			if rare or outsider or grade==Size.TROPHY: out.fish_union+=p
			var quote:int=Purse.worth(f.catalog[row],snappedf(cm,.1),"bag")
			out.gross_quote_points+=p*quote
			out.small_half_points+=p*(Purse.live_reward(f.catalog[row],snappedf(cm,.1)) if snappedf(cm,.1)<=Purse.LIVE_CM else quote)
	f.index=was
	return out

static func panel(f,outside_rows:Array,extra:bool=false)->Dictionary:
	var policies:Dictionary={"base":[-1.0,.05,1.0],"rare_1_5":[-1.0,.05,1.5],"rare_2":[-1.0,.05,2.0],"rare_4":[-1.0,.05,4.0]}
	if f._spot_place=="sanbit_reservoir":
		policies.merge({"legacy_gt1":[-2.0,.05,1.0],"away_20":[-1.0,.20,1.0],"gate_day":[1.0,.05,1.0],"gate_night":[.7,.05,1.0]})
		if extra:
			policies.merge({"gate_night_2":[.7,.05,2.0],"gate_night_4":[.7,.05,4.0],"gate_night_away4":[.7,.20,1.0]})
	var out:Dictionary={}
	for name in policies:
		var a:Array=policies[name]
		var snap:Dictionary=snapshot(f,float(a[0]),float(a[1]),float(a[2]))
		var stat:Dictionary=summarize(f,snap.mass,outside_rows)
		stat["suits"]=snap.suits
		stat["wait_mult"]=snap.wait_mult
		stat["continuous"]=snap.continuous
		out[name]=stat
	return out
