extends RefCounted
## The mudflat's shape in GDScript: the twin of TidalShape.gdshaderinc, which
## draws it. Change a number on both sides together.

const HEAD_Z := 20.0
const SEA_Z := -150.0
const DIKE_TOP := 3.2


static func h(x: float, y: float) -> float:
	var a := fposmod(x * .1031, 1.0)
	var b := fposmod(y * .1031, 1.0)
	var d := a * (b + 33.33) + b * (a + 33.33) + a * (a + 33.33)
	return fposmod((fposmod(a + d, 1.0) + fposmod(b + d, 1.0)) * fposmod(a + d, 1.0), 1.0)


static func n(x: float, y: float) -> float:
	var ix := floorf(x)
	var iy := floorf(y)
	var fx := x - ix
	var fy := y - iy
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	return lerpf(lerpf(h(ix, iy), h(ix + 1.0, iy), fx), lerpf(h(ix, iy + 1.0), h(ix + 1.0, iy + 1.0), fx), fy)


static func cx(z: float) -> float:
	return 6.0 * sin(z * .03) + 2.5 * sin(z * .085 + 1.3) - (6.0 * sin(HEAD_Z * .03) + 2.5 * sin(HEAD_Z * .085 + 1.3))


static func half_width(z: float) -> float:
	return 6.5 + .07 * maxf(0.0, HEAD_Z - z)


static func creek(x: float, z: float) -> float:
	if z > HEAD_Z: return Vector2(x, z - HEAD_Z).length() - half_width(HEAD_Z)
	return absf(x - cx(z)) - half_width(z)


static func shore(x: float, z: float) -> float:
	return minf(creek(x, z), z - SEA_Z)


static func runnel(x: float, z: float, d: float) -> float:
	var side := 1.0 if x > cx(z) else -1.0
	var gx := (n(x * .11 + 17.0, z * .11 + 17.0) - .5) * 7.0 + (n(x * .43 + 3.0, z * .43 + 3.0) - .5) * 1.5
	var gz := (n(x * .11 + 3.0, z * .11 + 41.0) - .5) * 9.0 + (n(x * .43 + 23.0, z * .43 + 7.0) - .5) * 1.7
	var along := z + gz + side * 40.0
	var e := maxf(d + gx * clampf(d / 6.0, 0.0, 1.0), 0.0)
	var i := floorf(along / 15.0)
	var f := along - (i + .5) * 15.0 + (h(i, side * 57.0 + 60.0) - .5) * 5.0
	var long := 16.0 + 34.0 * h(i * 1.7 + 200.0, side * 13.0 + 5.0)
	var k := clampf(1.0 - e / long, 0.0, 1.0)
	if k <= 0.0: return 0.0
	var a := absf(f)
	var cut := (1.0 - smoothstep(.12, 1.0, a / (.30 + 1.15 * k * k))) * (.09 + .40 * k) * smoothstep(0.0, .12, k)
	var slant := e - 1.3 * a
	if slant < 0.0: return cut
	var bi := floorf(slant / 5.5)
	var seed_ := h(bi + 300.0 + i * 7.0, (3.0 if f > 0.0 else 9.0) + side)
	var bf := slant - (bi + .5) * 5.5 + (seed_ - .5) * 3.0
	var bk := clampf(1.0 - a / (3.0 + 4.5 * fposmod(seed_ * 7.13, 1.0)), 0.0, 1.0) * smoothstep(0.0, .2, k)
	return maxf(cut, (1.0 - smoothstep(.1, 1.0, absf(bf) / (.12 + .52 * bk))) * (.03 + .20 * bk) * smoothstep(0.0, .25, bk))


static func height(x: float, z: float) -> float:
	var d := shore(x, z)
	if d < 0.0:
		return -(.13 + .12 * smoothstep(0.0, .5, -d) + minf(3.2, -d * .55) + (n(x * .35, z * .35) - .5) * .10 * smoothstep(0.0, .8, -d))
	var u := d + (n(x * .23, z * .23) - .5) * 2.8 * smoothstep(.2, 2.5, d) + (n(x * .71 + 9.0, z * .71 + 9.0) - .5) * .8 * smoothstep(.1, 1.2, d)
	var t := clampf(u / 7.5, 0.0, 1.0)
	var rise := .64 * t * (2.0 - t)
	var stray := (n(x * .21 + 60.0, z * .21 + 60.0) - .5) * 2.6 + (n(x * .9 + 14.0, z * .9 + 14.0) - .5) * .7
	var q := rise / .118 + stray
	var tread := (floorf(q) + smoothstep(.58, .97, fposmod(q, 1.0)) - stray) * .118
	var bank := 1.0 - smoothstep(5.0, 9.0, d)
	var y := -.13 + .13 * smoothstep(0.0, .4, d) + lerpf(rise, tread, .95 * smoothstep(.40, .62, n(x * .13 + 31.0, z * .13 + 31.0)) * bank)
	y += (n(x * 1.35 + 40.0, z * 1.35 + 40.0) - .5) * .055 * bank * smoothstep(.3, 1.5, d)
	y += .14 * smoothstep(7.0, 45.0, d) + (n(x * .06, z * .06) - .5) * .12 * smoothstep(4.0, 12.0, d) + (n(x * .31 + 5.0, z * .31 + 5.0) - .5) * .045 * smoothstep(3.0, 8.0, d)
	if z < 13.0: y -= runnel(x, z, d) * (1.0 - smoothstep(9.0, 13.0, z)) * smoothstep(-146.0, -138.0, z)
	y = maxf(y, -.112)
	if z > 22.0: y = maxf(y, smoothstep(22.0, 30.0, z) * DIKE_TOP - smoothstep(38.0, 44.0, z) * (DIKE_TOP - 1.0))
	return y


static func marsh(x: float, z: float) -> float:
	var d := shore(x, z)
	if d < 3.2: return 0.0
	var near := smoothstep(-16.0, 10.0, z) * (1.0 - smoothstep(22.4, 23.4, z))
	var levee := .52 * smoothstep(4.0, 6.5, d) * (1.0 - smoothstep(9.0, 15.0, d)) * smoothstep(-70.0, -30.0, z)
	var where := maxf(near, levee) * smoothstep(3.2, 5.5, d)
	if where < .02: return 0.0
	var grown := n(x * .085 + 11.0, z * .085 + 11.0) * .62 + n(x * .29 + 5.0, z * .29 + 5.0) * .38
	return smoothstep(0.0, .13, grown - lerpf(.86, .40, where)) * smoothstep(.02, .2, where)
