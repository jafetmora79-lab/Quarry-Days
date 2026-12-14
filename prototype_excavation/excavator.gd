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

## Bites with `dt` seconds' worth of `digger` at `center`. Returns {"removed": PackedFloat32Array (m3 per material),
## "total": m3, "blocked": material or -1, "ready": bool}. Only ground that was solid and is now gone is counted.
func dig(digger: DigTool, center: Vector3, basis: Basis, dt: float) -> Dictionary:
	var removed := PackedFloat32Array([0, 0, 0, 0])
	var res := {"removed": removed, "total": 0.0, "blocked": -1, "ready": true}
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
				buffer.set_voxel_f(now, x, y, z, VoxelBuffer.CHANNEL_SDF)
				changed = true
				var gone := clampf(0.5 - old, 0.0, 1.0) - clampf(0.5 - now, 0.0, 1.0)
				if gone > 0.0:
					var v := gone * VOXEL * VOXEL * VOXEL
					removed[m] += v
					res["total"] += v
	if changed:
		tool.paste(lo, buffer, 1 << VoxelBuffer.CHANNEL_SDF)
		last_box = AABB(lo, size)
	res["removed"] = removed
	return res
