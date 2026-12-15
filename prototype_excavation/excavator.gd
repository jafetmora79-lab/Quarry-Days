class_name Excavator
extends RefCounted
## THE digging API. Everything that removes ground (hand tools now, machines later) calls dig().

const VOXEL := 0.2
const BAND := 1.5            ## voxels: how far from the surface the stored distance is meaningful

var terrain: Node
var tool: Object            ## VoxelTool of the terrain
var geology: Geology
var buffer := VoxelBuffer.new()
var last_box := AABB()

func _init(t: Node, g: Geology) -> void:
	terrain = t
	geology = g
	tool = t.get_voxel_tool()
	tool.channel = VoxelBuffer.CHANNEL_SDF

## Bites with `dt` seconds' worth of `digger` at `center`, taking at most `limit` m3 (the room left in whatever receives it).
## Returns {"removed": PackedFloat64Array (m3 per material), "total": m3, "blocked": material or -1, "capped": bool, "ready": bool}.
## Only ground that was solid and is now gone is counted, measured from the values the terrain actually stores.
## `floor_at` (x, z) -> height or NAN: nothing below that height is taken (levels and planned surfaces).
func dig(digger: DigTool, center: Vector3, basis: Basis, dt: float, limit := INF, floor_at := Callable()) -> Dictionary:
	var removed := PackedFloat64Array([0, 0, 0, 0, 0])
	var half := Site.half()
	var bottom := Site.dig_floor()
	var floors := {}     # one height per column
	var far_sq := pow(digger.reach_radius() + 2.5 * VOXEL, 2.0)
	var res := {"removed": removed, "total": 0.0, "blocked": -1, "capped": false, "ready": true}
	# only as big as the shape can reach: the copy, the loop, the write back and the re-meshing all grow with this box
	var reach := minf(digger.radius * 1.6, digger.reach_radius()) + 3.0 * VOXEL
	var lo := Vector3i(((center - Vector3.ONE * reach) / VOXEL).floor())
	var hi := Vector3i(((center + Vector3.ONE * reach) / VOXEL).ceil())
	var size := hi - lo + Vector3i.ONE
	if not tool.is_area_editable(AABB(lo, size)):
		res["ready"] = false
		return res
	buffer.create(size.x, size.y, size.z)
	tool.copy(lo, buffer, 1 << VoxelBuffer.CHANNEL_SDF)
	var step := digger.speed * digger.strength * dt
	var changed := false
	var plan: Array = []     # voxels that lose material: [x, y, z, old, new, solid share lost, material]
	var planned := 0.0
	for z in size.z:
		for y in size.y:
			# only the stretch of this row that lies inside the brush's reach
			var rest := far_sq - pow((lo.y + y) * VOXEL - center.y, 2.0) - pow((lo.z + z) * VOXEL - center.z, 2.0)
			if rest <= 0.0:
				continue
			var span := sqrt(rest)
			var from := maxi(0, ceili((center.x - span) / VOXEL) - lo.x)
			var to := mini(size.x, floori((center.x + span) / VOXEL) - lo.x + 1)
			for x in range(from, to):
				var p := Vector3(lo.x + x, lo.y + y, lo.z + z) * VOXEL
				var d := digger.distance(p - center, basis) / VOXEL
				if d > 2.5:
					continue
				var old := buffer.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF)
				# The untouched ground holds large distances far from its surface; next to a new hole those would crease
				# the mesh into spikes. Trimming them changes no voxel from solid to air or back.
				var trimmed := clampf(old, -BAND, BAND)
				if trimmed != old:
					buffer.set_voxel_f(trimmed, x, y, z, VoxelBuffer.CHANNEL_SDF)
					changed = true
					old = trimmed
				if d > 1.0:
					continue
				var target := minf(-d, BAND)
				if floor_at.is_valid():
					var column := Vector2i(x, z)
					if not floors.has(column):
						floors[column] = floor_at.call(p.x, p.z)
					var h: float = floors[column]
					if not is_nan(h):
						target = minf(target, (p.y - h) / VOXEL)
				if target <= old or old >= 1.0:
					continue
				if absf(p.x) > half or absf(p.z) > half or p.y < bottom:
					continue
				var m := geology.at(p)
				var bite := digger.power[m]
				if bite <= 0.0:
					if old < 0.0 and d < 0.0:
						res["blocked"] = m
					continue
				# deep voxels hold large negative values: start from just under the surface, so a face opens at once
				var now := minf(target, maxf(old, -1.0) + step * bite)
				var share := clampf(0.5 - old, 0.0, 1.0) - clampf(0.5 - now, 0.0, 1.0)
				plan.append([x, y, z, old, now, maxf(share, 0.0), m])
				planned += maxf(share, 0.0) * VOXEL * VOXEL * VOXEL
	return _commit(lo, size, plan, planned, limit, changed, res)

## Writes a planned set of voxel changes, never taking more than `limit`, and counts what really went.
func _commit(lo: Vector3i, size: Vector3i, plan: Array, planned: float, limit: float, changed: bool, res: Dictionary) -> Dictionary:
	var removed: PackedFloat64Array = res["removed"]
	# If it would not all fit, every voxel gives up the same fraction, so a partial bite has the same shape as a full one.
	var part := 1.0
	if planned > limit:
		part = maxf(0.0, limit) / planned
		res["capped"] = true
	var total := 0.0
	for c: Array in plan:
		var old: float = c[3]
		var now: float = c[4]
		if part < 1.0 and c[5] > 0.0:
			now = 0.5 - (clampf(0.5 - old, 0.0, 1.0) - c[5] * part)
		buffer.set_voxel_f(now, c[0], c[1], c[2], VoxelBuffer.CHANNEL_SDF)
		var stored := buffer.get_voxel_f(c[0], c[1], c[2], VoxelBuffer.CHANNEL_SDF)
		var v := (clampf(0.5 - old, 0.0, 1.0) - clampf(0.5 - stored, 0.0, 1.0)) * VOXEL * VOXEL * VOXEL
		if total + v > limit + 1e-9:     # rounding in the stored value must never overfill
			buffer.set_voxel_f(old, c[0], c[1], c[2], VoxelBuffer.CHANNEL_SDF)
			res["capped"] = true
			# writing a stored value back can land one rounding step off: count that too, so nothing goes missing
			v = (clampf(0.5 - old, 0.0, 1.0) - clampf(0.5 - buffer.get_voxel_f(c[0], c[1], c[2], VoxelBuffer.CHANNEL_SDF), 0.0, 1.0)) * VOXEL * VOXEL * VOXEL
			changed = true
		changed = true
		removed[c[6]] += v
		total += v
	res["total"] = total
	if changed:
		tool.paste(lo, buffer, 1 << VoxelBuffer.CHANNEL_SDF)
		last_box = AABB(lo, size)
	res["removed"] = removed
	return res

const MAX_BUMP := 0.3     ## the rake only works ground standing at most this far above its level

## The rake: skims the exposed top of each column in a rectangle, by at most `depth` per pass, never below `target` (x, z).
## Columns standing higher than MAX_BUMP (banks, walls, columns) are left alone, so it cannot dig into anything.
## `done` remembers how much each column has given in the current pass.
func skim(center: Vector3, forward: Vector3, half_width: float, half_length: float, target: Callable, depth: float,
		done: Dictionary, power: PackedFloat32Array, limit: float) -> Dictionary:
	var removed := PackedFloat64Array([0, 0, 0, 0, 0])
	var res := {"removed": removed, "total": 0.0, "capped": false, "ready": true, "tall": 0, "hard": 0}
	var right := forward.cross(Vector3.UP)
	var reach := Vector2(half_width, half_length).length()
	var columns: Array = []      # [voxel x, voxel z, target height]
	var low := INF
	var high := -INF
	for z in range(floori((center.z - reach) / VOXEL), ceili((center.z + reach) / VOXEL) + 1):
		for x in range(floori((center.x - reach) / VOXEL), ceili((center.x + reach) / VOXEL) + 1):
			var p := Vector3(x * VOXEL, 0.0, z * VOXEL)
			var off := p - Vector3(center.x, 0.0, center.z)
			if absf(off.dot(right)) > half_width or absf(off.dot(forward)) > half_length:
				continue
			if absf(p.x) > Site.half() or absf(p.z) > Site.half():
				continue
			var h: float = target.call(p.x, p.z)
			if is_nan(h) or h < Site.dig_floor():
				continue
			columns.append([x, z, h])
			low = minf(low, h)
			high = maxf(high, h)
	if columns.is_empty():
		return res
	var lo := Vector3i(floori((center.x - reach) / VOXEL) - 1, floori(low / VOXEL) - 2, floori((center.z - reach) / VOXEL) - 1)
	var hi := Vector3i(ceili((center.x + reach) / VOXEL) + 1, ceili((high + MAX_BUMP) / VOXEL) + 2, ceili((center.z + reach) / VOXEL) + 1)
	var size := hi - lo + Vector3i.ONE
	if not tool.is_area_editable(AABB(lo, size)):
		res["ready"] = false
		return res
	buffer.create(size.x, size.y, size.z)
	tool.copy(lo, buffer, 1 << VoxelBuffer.CHANNEL_SDF)
	var changed := false
	for z in size.z:
		for y in size.y:
			for x in size.x:
				var v := buffer.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF)
				if clampf(v, -BAND, BAND) != v:
					buffer.set_voxel_f(clampf(v, -BAND, BAND), x, y, z, VoxelBuffer.CHANNEL_SDF)
					changed = true
	var plan: Array = []
	var planned := 0.0
	for c: Array in columns:
		var x: int = c[0] - lo.x
		var z: int = c[1] - lo.z
		var h_target: float = c[2]
		var top := ceili((h_target + MAX_BUMP) / VOXEL) - lo.y
		if buffer.get_voxel_f(x, top, z, VoxelBuffer.CHANNEL_SDF) <= 0.0:
			res["tall"] += 1
			continue
		var y := top - 1
		var bottom := floori(h_target / VOXEL) - lo.y - 1
		while y >= bottom and buffer.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF) > 0.0:
			y -= 1
		if y < bottom:
			continue          # already below the level
		var s0 := buffer.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF)
		var s1 := buffer.get_voxel_f(x, y + 1, z, VoxelBuffer.CHANNEL_SDF)
		var h := (y + lo.y + clampf(-s0 / maxf(s1 - s0, 0.0001), 0.0, 1.0)) * VOXEL
		if h <= h_target + 0.005:
			continue
		var m := geology.at(Vector3(c[0] * VOXEL, (y + lo.y) * VOXEL, c[1] * VOXEL))
		if power[m] <= 0.0:
			res["hard"] += 1
			continue
		var key := Vector2i(c[0], c[1])
		var given: float = done.get(key, 0.0)
		var allow := depth * power[m] - given
		if allow <= 0.001:
			continue
		var h_new := maxf(h_target, h - allow)
		done[key] = given + (h - h_new)
		for yy in range(floori(h_new / VOXEL) - 1 - lo.y, y + 3):
			var old := buffer.get_voxel_f(x, yy, z, VoxelBuffer.CHANNEL_SDF)
			var now := minf((yy + lo.y) - h_new / VOXEL, BAND)
			if now <= old:
				continue
			var share := maxf(clampf(0.5 - old, 0.0, 1.0) - clampf(0.5 - now, 0.0, 1.0), 0.0)
			var at := Vector3(c[0], yy + lo.y, c[1]) * VOXEL
			plan.append([x, yy, z, old, now, share, geology.at(at)])
			planned += share * VOXEL * VOXEL * VOXEL
	return _commit(lo, size, plan, planned, limit, changed, res)
