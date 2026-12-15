class_name Excavator
extends RefCounted
## THE digging API. Everything that removes ground (hand tools now, machines later) calls dig().

const VOXEL := 0.2
const DIG_HALF := 10.0      ## only this square (metres either side of the middle) can be dug
const DIG_FLOOR := -8.0     ## and nothing below this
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
func dig(digger: DigTool, center: Vector3, basis: Basis, dt: float, limit := INF) -> Dictionary:
	var removed := PackedFloat64Array([0, 0, 0, 0])
	var res := {"removed": removed, "total": 0.0, "blocked": -1, "capped": false, "ready": true}
	var reach := digger.radius * 1.6 + 3.0 * VOXEL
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
			for x in size.x:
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
				if target <= old or old >= 1.0:
					continue
				if absf(p.x) > DIG_HALF or absf(p.z) > DIG_HALF or p.y < DIG_FLOOR:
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
