extends "res://tools/CheckedTree.gd"
## CI: (?m)^AQ_GRAVEL_PASS cases=10$
## Preserve the complete indexed surface, including coincident poles,
## tangents, color/UV/normal, format and AABB. The original emitter is the oracle.
const M := preload("res://assets/AquariumMeshes.gd")

func _initialize() -> void:
	var cases := 0
	for id: int in [1,2,3,4,5,6,19,12345,1000000]:
		var stones := []
		var tall: float = [-1.0,1.0,-1.0][(id-1)%3]
		for i in 34:
			var s := id*41.0+i*3.17
			var side := -tall if i%3 else tall
			var x := side*(1.86+0.34*M.salt(s))
			var z := -0.95+2.05*pow(M.salt(s+1.0),1.4)
			var r := 0.022+0.055*pow(M.salt(s+2.0),2.0)
			var tone := 0.45+0.55*M.salt(s+3.0)
			stones.append([Vector3(x,M.bed_height(x,z)+r*0.2,z),Vector3(r,r*0.62,r*0.85),
				s,Color(tone,tone*0.95,tone*0.86)])
		if not _same(stones):
			quit(1)
			return
		cases+=1
	# Repeated exact stones must deduplicate globally; identical geometry
	# with different vertex color must not. Add coincident poles/anisotropy.
	var row := [Vector3(1,-1,0.25),Vector3(0.12,0.0744,0.102),5.0,Color(0.7,0.665,0.602)]
	var tint_change := row.duplicate()
	tint_change[3]=Color(0.8,0.76,0.688)
	var shape_change := row.duplicate()
	shape_change[1]=Vector3(0.12,0.0744,0.06)
	if not _same([row,row,tint_change,shape_change,row]):
		quit(1)
		return
	print("AQ_GRAVEL_PASS cases=",cases+1)
	quit()

func _same(stones: Array) -> bool:
	var original := M.surface()
	for stone: Array in stones:
		M.pebble(original,stone[0],stone[1],stone[2],stone[3])
	var a := M.finish(original)
	var b := M.gravel(stones)
	var same := a.get_aabb()==b.get_aabb() and a.surface_get_format(0)==b.surface_get_format(0) and var_to_bytes(a.surface_get_arrays(0))==var_to_bytes(b.surface_get_arrays(0))
	if not same:
		printerr("AQ_GRAVEL_FAIL surface parity")
	return same
