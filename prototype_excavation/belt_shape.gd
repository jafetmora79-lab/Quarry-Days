class_name BeltShape
extends RefCounted
## The shape of a conveyor: plans a smooth path between two ends (level curves, eased slopes) and sweeps the kit's own
## cross-section along it, so a belt is one continuous piece however it turns. Pure geometry: nothing here moves material.

const HB := 0.37                 ## half width of the moving belt (the kit's measures)
const HO := 0.5                  ## half width over the rails
const RAIL := 0.34
const TOP := 0.265               ## belt surface above the frame's base
const DRUM := 0.1325
const TILE := 0.5                ## metres per belt picture
const RADII := [2.0, 1.6, 1.3, 1.0]
const MAX_TURN := 3.4            ## radians one curve may turn
const EASE := 1.2                ## metres over which a slope begins or ends

enum {FRAME, SLOT, ROLLER, BELT}

# ------------------------------------------------------------------ planning

## From a to b. d0 and d1 are the directions it must leave and arrive in (ZERO: free). level_end: arrives level even if d1 is free.
## {ok, why, pts, tans, turn}: points on the belt surface and the travel direction at each.
static func plan(a: Vector3, b: Vector3, d0: Vector3, d1: Vector3, level_end := false) -> Dictionary:
	var pa := Vector2(a.x, a.z)
	var pb := Vector2(b.x, b.z)
	var chord := pa.distance_to(pb)
	var h0 := Vector2(d0.x, d0.z)
	var h1 := Vector2(d1.x, d1.z)
	var fix0 := h0.length() > 0.01
	var fix1 := h1.length() > 0.01
	if chord < 0.4:
		return {"ok": false, "why": "too steep"}
	var route := {}
	for r: float in RADII:
		var got := _route(pa, pb, h0.angle(), h1.angle(), fix0, fix1, r)
		if got.is_empty():
			continue
		if route.is_empty() or got["len"] < route["len"] * 0.8:
			route = got
		if route["len"] <= chord * 1.35 + 1.5:
			break
	if route.is_empty() or route["len"] > chord * 3.0 + 6.0:
		return {"ok": false, "why": "too tight a turn: take the end further out"}
	# the climb: one steady slope, eased in and out where it has to match what it joins
	var ln: float = route["len"]
	var e := minf(EASE, ln * 0.35)
	var s0 := d0.y / h0.length() if fix0 else 0.0
	var s1 := d1.y / h1.length() if fix1 else 0.0
	var e0 := e if fix0 else 0.0
	var e1 := e if fix1 or level_end else 0.0
	var s := (b.y - a.y - (s0 * e0 + s1 * e1) * 0.5) / (ln - (e0 + e1) * 0.5)
	var flat := absf(s) < 1e-4 and absf(s0) < 1e-4 and absf(s1) < 1e-4
	# where to put points: close together where it bends, only at the ends of what is straight
	var at: Array = [0.0, ln]
	var u := 0.0
	for g: Dictionary in route["segs"]:
		if g["turn"] != 0.0:
			var n := maxi(1, ceili(absf(g["turn"]) / deg_to_rad(7.5)))
			for i in n + 1:
				at.append(u + float(g["len"]) * i / n)
		u += g["len"]
	if not flat:
		for i in 7:
			at.append(e0 * i / 6.0)
			at.append(ln - e1 * i / 6.0)
	at.sort()
	var pts: Array = []
	var tans: Array = []
	var last := -1.0
	for q: float in at:
		if q - last < 0.03 and q < ln - 1e-6:
			continue
		if q >= ln - 1e-6 and last > ln - 0.03:
			if last > ln - 1e-6:
				continue
			if pts.size() > 1:
				pts.pop_back()
				tans.pop_back()
		last = q
		var w := _along(route["segs"], q)
		var y := a.y
		var sl := s
		if q < e0:
			sl = lerpf(s0, s, q / e0)
			y += (s0 + sl) * 0.5 * q
		else:
			y += (s0 + s) * 0.5 * e0 + s * (minf(q, ln - e1) - e0)
			if q > ln - e1 and e1 > 0.0:
				var k := q - (ln - e1)
				sl = lerpf(s, s1, k / e1)
				y += (s + sl) * 0.5 * k
		var p: Vector2 = w[0]
		pts.append(Vector3(p.x, y, p.y))
		tans.append(Vector3(cos(w[1]), sl, sin(w[1])).normalized())
	pts[0] = a
	pts[pts.size() - 1] = b
	return {"ok": true, "why": "", "pts": pts, "tans": tans, "slope": s, "len": ln}

## Curve, straight, curve: the shortest of the ways round with radius r, or {}.
static func _route(a: Vector2, b: Vector2, t0: float, t1: float, fix0: bool, fix1: bool, r: float) -> Dictionary:
	if not fix0 and not fix1:
		return {"len": a.distance_to(b), "segs": [_seg(a, (b - a).angle(), 0.0, a.distance_to(b))]}
	if not fix0:
		# only the arrival is fixed: plan it backwards and turn it round
		var back := _route(b, a, t1 + PI, 0.0, true, false, r)
		if back.is_empty():
			return {}
		var segs: Array = []
		for g: Dictionary in back["segs"]:
			var e := _along([g], g["len"])
			segs.push_front(_seg(e[0], e[1] + PI, -float(g["turn"]), g["len"]))
		return {"len": back["len"], "segs": segs}
	var best := {}
	for s0: float in [1.0, -1.0]:
		var c0 := a + _perp(t0) * s0 * r
		for s1: float in ([1.0, -1.0] if fix1 else [0.0]):
			var c1 := b + _perp(t1) * s1 * r
			var v := c1 - c0
			var d := v.length()
			var off := (s0 - s1) * r            # how far the straight sits off the line of centres
			if d < absf(off) or d < 1e-4:
				continue
			var st := sqrt(d * d - off * off)
			var th := v.angle() + asin(clampf(off / d, -1.0, 1.0))
			var a0 := _wrap(s0 * (th - t0))
			var a1 := _wrap(s1 * (t1 - th)) if fix1 else 0.0
			if a0 > MAX_TURN or a1 > MAX_TURN:
				continue
			var ln := st + (a0 + a1) * r
			if best.is_empty() or ln < best["len"]:
				var segs: Array = []
				var p := a
				if a0 > 0.0:
					segs.append(_seg(p, t0, s0 * a0, a0 * r))
				p = c0 - _perp(th) * s0 * r
				if st > 1e-3:
					segs.append(_seg(p, th, 0.0, st))
				p += Vector2.from_angle(th) * st
				if a1 > 0.0:
					segs.append(_seg(p, th, s1 * a1, a1 * r))
				best = {"len": ln, "segs": segs}
	return best

static func _seg(p: Vector2, ang: float, turn: float, ln: float) -> Dictionary:
	return {"p": p, "ang": ang, "turn": turn, "len": ln}

static func _perp(ang: float) -> Vector2:
	return Vector2(-sin(ang), cos(ang))

static func _wrap(x: float) -> float:
	var w := fposmod(x, TAU)
	return 0.0 if w > TAU - 1e-3 or w < 1e-3 else w

static func _along(segs: Array, q: float) -> Array:
	for i in segs.size():
		var g: Dictionary = segs[i]
		var ln: float = g["len"]
		if q <= ln or i == segs.size() - 1:
			q = minf(q, ln)
			var ang: float = g["ang"]
			if g["turn"] == 0.0:
				return [(g["p"] as Vector2) + Vector2.from_angle(ang) * q, ang]
			var sg := signf(g["turn"])
			var r := ln / absf(g["turn"])
			var now := ang + sg * q / r
			return [(g["p"] as Vector2) + (_perp(ang) - _perp(now)) * sg * r, now]
		q -= ln
	return []

## A level arc: [points, directions]. Positive degrees turn right.
static func arc(a: Vector3, fwd: Vector3, deg: float, r: float) -> Array:
	var p: Array = []
	var t: Array = []
	var side := fwd.cross(Vector3.UP) * signf(deg)
	for i in 13:
		var th := deg_to_rad(absf(deg)) * i / 12.0
		p.append(a + (fwd * sin(th) + side * (1.0 - cos(th))) * r)
		t.append(fwd * cos(th) + side * sin(th))
	return [p, t]

# ------------------------------------------------------------------ drawing

var st: Array = [SurfaceTool.new(), SurfaceTool.new(), SurfaceTool.new(), SurfaceTool.new()]
var used := [false, false, false, false]
var pts: Array
var tans: Array
var cum: Array

func _init(p: Array, t: Array) -> void:
	pts = p
	tans = t
	cum = [0.0]
	for i in range(1, p.size()):
		cum.append(float(cum[i - 1]) + (p[i] as Vector3).distance_to(p[i - 1]))
	for s: SurfaceTool in st:
		s.begin(Mesh.PRIMITIVE_TRIANGLES)

func length() -> float:
	return cum.back()

## [point, direction] at a distance along the path; below 0 or past the end it runs straight on.
func at(d: float) -> Array:
	if d <= 0.0:
		return [(pts[0] as Vector3) + (tans[0] as Vector3) * d, tans[0]]
	if d >= length():
		return [(pts.back() as Vector3) + (tans.back() as Vector3) * (d - length()), tans.back()]
	var i := clampi(cum.bsearch(d) - 1, 0, pts.size() - 2)
	var f := (d - float(cum[i])) / maxf(float(cum[i + 1]) - float(cum[i]), 1e-6)
	return [(pts[i] as Vector3).lerp(pts[i + 1], f), (tans[i] as Vector3).lerp(tans[i + 1], f).normalized()]

func _tri(k: int, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
	var s: SurfaceTool = st[k]
	used[k] = true
	var v := [[a, na, ua], [b, nb, ub], [c, nc, uc]]
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		v = [v[0], v[2], v[1]]
	for q: Array in v:
		s.set_normal(q[1])
		s.set_uv(q[2])
		s.add_vertex(q[0])

func _quad(k: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	_tri(k, a, b, c, n, n, n)
	_tri(k, a, c, d, n, n, n)

## Runs a closed outline (x across, y up from the belt surface) along the path from d0 to d1. `tiles`: belt pictures per metre.
func sweep(k: int, prof: Array, d0: float, d1: float, tiles := 0.0) -> void:
	var ds: Array = [d0]
	for c: float in cum:
		if c > d0 + 0.01 and c < d1 - 0.01:
			ds.append(c)
	ds.append(d1)
	var rings: Array = []
	for d: float in ds:
		var w := at(d)
		var x := (w[1] as Vector3).cross(Vector3.UP).normalized()
		rings.append([w[0], x, x.cross(w[1]), w[1], d])
	var area := 0.0
	for j in prof.size():
		area += (prof[j] as Vector2).cross(prof[(j + 1) % prof.size()])
	for i in rings.size() - 1:
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		for j in prof.size():
			var p: Vector2 = prof[j]
			var q: Vector2 = prof[(j + 1) % prof.size()]
			var n := Vector2((q - p).y, -(q - p).x).normalized() * signf(area)
			var na: Vector3 = r0[1] * n.x + r0[2] * n.y
			var nb: Vector3 = r1[1] * n.x + r1[2] * n.y
			var a := _on(r0, p)
			var b := _on(r0, q)
			var c := _on(r1, q)
			var e := _on(r1, p)
			var vp := (p.x + HB) / (2.0 * HB)
			var vq := (q.x + HB) / (2.0 * HB)
			_tri(k, a, b, c, na, na, nb, Vector2(r0[4] * tiles, vp), Vector2(r0[4] * tiles, vq), Vector2(r1[4] * tiles, vq))
			_tri(k, a, c, e, na, nb, nb, Vector2(r0[4] * tiles, vp), Vector2(r1[4] * tiles, vq), Vector2(r1[4] * tiles, vp))
	for r: Array in [rings[0], rings.back()]:
		var n: Vector3 = r[3] * (-1.0 if r == rings[0] else 1.0)
		for j in range(1, prof.size() - 1):
			_tri(k, _on(r, prof[0]), _on(r, prof[j]), _on(r, prof[j + 1]), n, n, n)

func _on(r: Array, p: Vector2) -> Vector3:
	return r[0] + r[1] * p.x + r[2] * p.y

static func rect(x0: float, x1: float, y0: float, y1: float) -> Array:
	return [Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]

## A cylinder across the belt, its middle `y` above the surface.
func drum(k: int, d: float, y: float, r: float, half: float, sides: int, tiles := 0.0) -> void:
	var w := at(d)
	var x := (w[1] as Vector3).cross(Vector3.UP).normalized()
	var up := x.cross(w[1])
	var c: Vector3 = w[0] + up * y
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var n0: Vector3 = up * cos(a0) + w[1] * sin(a0)
		var n1: Vector3 = up * cos(a1) + w[1] * sin(a1)
		var u0 := Vector2((d + a0 * r) * tiles, 0.0)
		var u1 := Vector2((d + a1 * r) * tiles, 0.0)
		_tri(k, c + n0 * r - x * half, c + n1 * r - x * half, c + n1 * r + x * half, n0, n1, n1, u0, u1, u1 + Vector2(0, 1))
		_tri(k, c + n0 * r - x * half, c + n1 * r + x * half, c + n0 * r + x * half, n0, n1, n0, u0, u1 + Vector2(0, 1), u0 + Vector2(0, 1))
		for sg: float in [-1.0, 1.0]:
			_tri(k, c + x * half * sg, c + n0 * r + x * half * sg, c + n1 * r + x * half * sg, x * sg, x * sg, x * sg)

## A flat plate of thickness t from line p0 to line p1 (each reaching `half` to both sides along x).
func plate(k: int, p0: Vector3, p1: Vector3, x: Vector3, x0: float, x1: float, t: Vector3) -> void:
	var c: Array = []
	for q: Vector3 in [p0, p1]:
		for u: Vector3 in [Vector3.ZERO, t]:
			c.append(q + x * x0 + u)
			c.append(q + x * x1 + u)
	var mid := (p0 + p1 + t) * 0.5 + x * (x0 + x1) * 0.5
	for f: Array in [[0, 1, 5, 4], [2, 3, 7, 6], [0, 1, 3, 2], [4, 5, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]:
		var n: Vector3 = ((c[f[1]] as Vector3) - (c[f[0]] as Vector3)).cross((c[f[3]] as Vector3) - (c[f[0]] as Vector3)).normalized()
		if n.dot(((c[f[0]] as Vector3) + (c[f[2]] as Vector3)) * 0.5 - mid) < 0.0:
			n = -n
		_quad(k, c[f[0]], c[f[1]], c[f[2]], c[f[3]], n)

## A trough that takes material down from `p0` to `p1`: a dark steel floor between two painted cheeks.
func chute(p0: Vector3, p1: Vector3, half: float, wall: float) -> void:
	var run := p1 - p0
	run.y = 0.0
	var x := run.normalized().cross(Vector3.UP)
	plate(SLOT, p0, p1, x, -half, half, Vector3.DOWN * 0.03)
	for sg: float in [-1.0, 1.0]:
		plate(FRAME, p0 - Vector3.UP * 0.03, p1 - Vector3.UP * 0.03, x, sg * half, sg * (half + 0.03), Vector3.UP * wall)

## The kit's conveyor between two distances. An end with a drum is a finished end; one without lies flush against what follows.
func conveyor(d0: float, d1: float, tiles: float, drum0: bool, drum1: bool, slots := true) -> void:
	var y := -TOP
	var left := [Vector2(HB, y), Vector2(0.475, y), Vector2(HO, y + 0.025), Vector2(HO, y + RAIL - 0.025), Vector2(0.475, y + RAIL), Vector2(HB, y + RAIL)]
	for sg: float in [1.0, -1.0]:
		sweep(FRAME, left.map(func(p: Vector2) -> Vector2: return Vector2(p.x * sg, p.y)), d0, d1)
	var ln := d1 - d0
	if slots and ln > 0.9:
		var n := maxi(1, roundi(ln / 2.0))
		for i in n:
			for sg: float in [1.0, -1.0]:
				sweep(SLOT, rect(sg * (HO - 0.002), sg * (HO + 0.008), y + 0.10, y + 0.19), d0 + ln * i / n + 0.25, d0 + ln * (i + 1) / n - 0.25)
	sweep(BELT, rect(-HB, HB, -0.03, 0.0), d0 + (DRUM if drum0 else 0.0), d1 - (DRUM if drum1 else 0.0), tiles)
	for e: Array in [[drum0, d0 + DRUM], [drum1, d1 - DRUM]]:
		if e[0]:
			drum(BELT, e[1], -DRUM, DRUM, HB, 14, tiles)
			drum(ROLLER, e[1], -DRUM, 0.04, HB + 0.02, 8)
	var d := d0 + 0.45
	while d < d1 - 0.3:
		drum(ROLLER, d, -0.065, 0.03, HB, 6)
		var w := at(d + 0.2)
		var x := (w[1] as Vector3).cross(Vector3.UP).normalized()
		var up := x.cross(w[1])
		var c: Vector3 = w[0] + up * (y + 0.02)
		plate(FRAME, c - w[1] * 0.03, c + w[1] * 0.03, x, -HB, HB, up * 0.05)
		d += 0.8

## The finished mesh, with the kit's own materials: [frame paint, slot, roller steel].  The belt surface comes separately.
func frame_mesh(mats: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	for k in [FRAME, SLOT, ROLLER]:
		if used[k]:
			(st[k] as SurfaceTool).commit(m)
			m.surface_set_material(m.get_surface_count() - 1, mats[k])
	return m

func belt_mesh() -> ArrayMesh:
	return (st[BELT] as SurfaceTool).commit() if used[BELT] else null
