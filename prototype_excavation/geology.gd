class_name Geology
extends RefCounted
## What the ground is made of, fixed before any digging: one material per 0.2 m cell, deterministic. The shader reads the same
## bytes as the digging code, so what you see is what you get paid for.

enum { DIRT, GRAVEL, BEDROCK, ORE }
const NAMES := ["Dirt", "Gravel", "Bedrock", "Copper ore"]
const COLORS := [Color(0.55, 0.36, 0.20), Color(0.62, 0.60, 0.55), Color(0.30, 0.32, 0.38), Color(0.93, 0.56, 0.18)]
const CELL := 0.2
const MIN := Vector3(-16.0, -9.6, -16.0)
const SIZE := Vector3i(160, 52, 160)
## The copper vein: one unbroken winding tube, from a small outcrop at the surface down into the bedrock.
const VEIN := [Vector3(-3.0, 0.05, -3.5), Vector3(-4.5, -1.6, -5.0), Vector3(-1.5, -3.2, -6.5), Vector3(2.5, -4.0, -4.0),
	Vector3(4.0, -5.4, -0.5), Vector3(1.0, -6.4, 3.0), Vector3(-3.0, -7.6, 5.0)]

var data := PackedByteArray()

func _init() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 1956
	noise.frequency = 0.16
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
