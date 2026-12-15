class_name MaterialStore
extends RefCounted
## A container of loose material: how much of each material it holds (m3), up to a capacity. Shovel, bucket, hopper and the
## "sold" tally are all this. Material only ever moves from one store to another, so nothing can be made or lost.
## Materials 0-4 are the ground's (Geology); 5 is crushed aggregate, made by the crusher.

var amounts := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
var capacity := 1.0

func _init(c := 1.0) -> void:
	capacity = c

func total() -> float:
	var t := 0.0
	for a in amounts:
		t += a
	return t

func space() -> float:
	return maxf(0.0, capacity - total())

func fraction() -> float:
	return clampf(total() / capacity, 0.0, 1.0)

func _fit(n: int) -> void:
	if amounts.size() < n:
		amounts.resize(n)

## Takes in newly dug material. The digging is limited beforehand, so it always fits.
func add(volumes: Variant) -> void:
	_fit(volumes.size())
	for m in volumes.size():
		amounts[m] += volumes[m]

## Moves up to `limit` m3 (never more than the other store has room for), keeping the mixture. Returns what moved, per material.
func move_to(to: MaterialStore, limit := INF) -> PackedFloat64Array:
	to._fit(amounts.size())
	var moved := PackedFloat64Array()
	moved.resize(amounts.size())
	var have := total()
	var n := minf(minf(have, limit), to.space())
	if n <= 0.0:
		return moved
	var part := 1.0 if n >= have else n / have
	for m in amounts.size():
		moved[m] = amounts[m] * part
		amounts[m] -= moved[m]
		to.amounts[m] += moved[m]
	return moved

## The material there is most of (for colours and sounds).
func main_material() -> int:
	var best := 0
	for m in amounts.size():
		if amounts[m] > amounts[best]:
			best = m
	return best

func clear() -> void:
	amounts.fill(0.0)
