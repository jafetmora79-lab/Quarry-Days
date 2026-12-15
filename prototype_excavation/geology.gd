class_name Geology
extends RefCounted
## What the ground is made of, fixed before any digging: one material per 0.2 m cell, deterministic. The shader reads the same
## bytes as the digging code, so what you see is what you get paid for.

enum { DIRT, GRAVEL, BEDROCK, ORE, TOPSOIL }
const COUNT := 5
const NAMES := ["Dirt", "Gravel", "Bedrock", "Copper ore", "Topsoil"]
const COLORS := [Color(0.55, 0.36, 0.20), Color(0.62, 0.60, 0.55), Color(0.30, 0.32, 0.38), Color(0.93, 0.56, 0.18), Color(0.29, 0.20, 0.12)]
const CELL := 0.2
static var MIN := Vector3(-16.0, -9.6, -16.0)
static var SIZE := Vector3i(160, 52, 160)
## The copper vein: one unbroken winding tube, from a small outcrop at the surface down into the bedrock.
const VEIN := [Vector3(-3.0, 0.05, -3.5), Vector3(-4.5, -1.6, -5.0), Vector3(-1.5, -3.2, -6.5), Vector3(2.5, -4.0, -4.0),
	Vector3(4.0, -5.4, -0.5), Vector3(1.0, -6.4, 3.0), Vector3(-3.0, -7.6, 5.0)]

var data := PackedByteArray()

func _init() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 1956
	noise.frequency = 0.16
	if Site.engineering:
		MIN = Vector3(-22.0, -13.0, -22.0)
		SIZE = Vector3i(220, 70, 220)
		_natural(noise)
		return
	MIN = Vector3(-16.0, -9.6, -16.0)
	SIZE = Vector3i(160, 52, 160)
	data.resize(SIZE.x * SIZE.y * SIZE.z)
	var i := 0
	for z in SIZE.z:
		for y in SIZE.y:
			for x in SIZE.x:
				var p := MIN + (Vector3(x, y, z) + Vector3.ONE * 0.5) * CELL
				var warp := noise.get_noise_2d(p.x, p.z)
				var m := DIRT
				if p.y < -4.4 + warp * 1.4:
					m = BEDROCK
				elif p.y < -1.8 + warp * 0.9:
					m = GRAVEL
				data[i] = m
				i += 1
	for s in VEIN.size() - 1:
		_tube(VEIN[s], VEIN[s + 1], noise)

## The engineering site: layers that dip, swell and thin, gravel lenses in the dirt, and three veins.
const VEINS := [
	[Vector3(-9.0, -0.9, 2.0), Vector3(-7.0, -2.2, -1.0), Vector3(-8.5, -3.6, -5.0), Vector3(-5.0, -5.5, -8.0), Vector3(-1.0, -7.5, -9.0)],
	[Vector3(10.0, -0.2, -8.0), Vector3(8.0, -2.5, -11.0), Vector3(11.0, -5.0, -13.0), Vector3(14.0, -8.0, -10.0)],
	[Vector3(5.0, -6.0, 9.0), Vector3(8.0, -7.5, 5.0), Vector3(7.0, -9.5, 0.0), Vector3(2.0, -10.0, -2.0)]]

func _natural(noise: FastNoiseLite) -> void:
	var broad := FastNoiseLite.new()
	broad.seed = 411
	broad.frequency = 0.045
	data.resize(SIZE.x * SIZE.y * SIZE.z)
	for z in SIZE.z:
		for x in SIZE.x:
			var wx := MIN.x + (x + 0.5) * CELL
			var wz := MIN.z + (z + 0.5) * CELL
			var a := broad.get_noise_2d(wx, wz)
			var b := broad.get_noise_2d(wx + 90.0, wz - 40.0)
			var fine := noise.get_noise_2d(wx, wz)
			var top := -(0.45 + 0.3 * a + 0.12 * fine)
			var gravel := -(3.0 + 2.2 * b + 0.5 * fine + 0.03 * wx)
			var rock := gravel - (2.6 + 1.6 * a + 0.4 * fine)
			for y in SIZE.y:
				var h := MIN.y + (y + 0.5) * CELL
				var m := DIRT
				if h > top:
					m = TOPSOIL
				elif h < rock:
					m = BEDROCK
				elif h < gravel or (h < -1.3 and noise.get_noise_3d(wx * 1.3, h * 3.0, wz * 1.3) > 0.5):
					m = GRAVEL
				data[x + SIZE.x * (y + SIZE.y * z)] = m
	for vein: Array in VEINS:
		for s in vein.size() - 1:
			_tube(vein[s], vein[s + 1], noise)

func _tube(a: Vector3, b: Vector3, noise: FastNoiseLite) -> void:
	var lo := _cell(a.min(b) - Vector3.ONE * 1.0)
	var hi := _cell(a.max(b) + Vector3.ONE * 1.0)
	for z in range(lo.z, hi.z + 1):
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var p := MIN + (Vector3(x, y, z) + Vector3.ONE * 0.5) * CELL
				var near := Geometry3D.get_closest_point_to_segment(p, a, b)
				if p.distance_to(near) < 0.55 + noise.get_noise_3dv(p * 3.0) * 0.3:
					data[x + SIZE.x * (y + SIZE.y * z)] = ORE

func _cell(p: Vector3) -> Vector3i:
	return Vector3i(((p - MIN) / CELL).floor()).clamp(Vector3i.ZERO, SIZE - Vector3i.ONE)

func at(p: Vector3) -> int:
	var c := _cell(p)
	return data[c.x + SIZE.x * (c.y + SIZE.y * c.z)]

func texture() -> ImageTexture3D:
	var images: Array[Image] = []
	var slice := SIZE.x * SIZE.y
	for z in SIZE.z:
		images.append(Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_R8, data.slice(z * slice, (z + 1) * slice)))
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_R8, SIZE.x, SIZE.y, SIZE.z, false, images)
	return t
