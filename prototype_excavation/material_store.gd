class_name MaterialStore
extends RefCounted
## A container of loose material: how much of each Geology material it holds (m3), up to a capacity. Shovel, bucket, hopper and the
## "sold" tally are all this. Material only ever moves from one store to another, so nothing can be made or lost.

var amounts := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0])
var capacity := 1.0

func _init(c := 1.0) -> void:
	capacity = c

func total() -> float:
	return amounts[0] + amounts[1] + amounts[2] + amounts[3] + amounts[4]

func space() -> float:
	return maxf(0.0, capacity - total())

func fraction() -> float:
	return clampf(total() / capacity, 0.0, 1.0)

## Takes in newly dug material. The digging is limited beforehand, so it always fits.
func add(volumes: Variant) -> void:
	for m in mini(volumes.size(), amounts.size()):
		amounts[m] += volumes[m]

## Moves up to `limit` m3 (never more than the other store has room for), keeping the mixture. Returns what moved, per material.
func move_to(to: MaterialStore, limit := INF) -> PackedFloat64Array:
	var moved := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0])
	var have := total()
	var n := minf(minf(have, limit), to.space())
	if n <= 0.0:
		return moved
	var part := 1.0 if n >= have else n / have
	for m in 5:
		moved[m] = amounts[m] * part
		amounts[m] -= moved[m]
		to.amounts[m] += moved[m]
	return moved

## The material there is most of (for colours and sounds).
func main_material() -> int:
	var best := 0
	for m in 5:
		if amounts[m] > amounts[best]:
			best = m
	return best
