class_name Economy
extends RefCounted
## Money, stores, prices and the four temporary upgrades. All the tuning numbers are here.
## (Brush size and strength are on DigTool; hardness is DigTool.power; capacities are below.)

const PRICES := [10.0, 20.0, 30.0, 150.0, 10.0, 45.0]      ## $ per m3: dirt, gravel, bedrock, copper ore, topsoil (as dirt), crushed aggregate
const AGGREGATE := 5
const MATERIAL_COLORS := [Color(0.55, 0.36, 0.20), Color(0.62, 0.60, 0.55), Color(0.30, 0.32, 0.38), Color(0.93, 0.56, 0.18), Color(0.29, 0.20, 0.12), Color(0.80, 0.76, 0.68)]
const HOPPER_CAPACITY := 4.0                   ## m3 waiting to be sold
const BARROW_CAPACITY := 4.0                   ## m3: one full wheelbarrow fills the hopper
const POUR_RATE := 4.0                         ## m3/s, bucket into hopper
const TIP_SECONDS := 0.25                      ## the shovel is busy this long while it empties
const UPGRADES := {
	"shovel": {"name": "Shovel size", "unit": "L", "values": [0.5, 0.8, 1.2, 1.7, 2.4], "costs": [30, 80, 180, 400]},
	"speed": {"name": "Digging speed", "unit": "x", "values": [1.0, 1.3, 1.6, 2.0, 2.5], "costs": [40, 110, 250, 550]},
	"bucket": {"name": "Bucket size", "unit": "L", "values": [2.0, 3.0, 4.5, 6.5, 9.0], "costs": [40, 100, 220, 480]},
	"selling": {"name": "Selling speed", "unit": "L/s", "values": [0.5, 0.8, 1.3, 2.0, 3.2], "costs": [30, 80, 180, 400]},
}

var money := 0.0
var levels := {"shovel": 0, "speed": 0, "bucket": 0, "selling": 0}
var hand := MaterialStore.new(0.5)             ## what is on the shovel
const BUCKETS := 3                              ## buckets available while testing (the final game starts with three and sells more)
var buckets: Array[MaterialStore] = [MaterialStore.new(2.0), MaterialStore.new(2.0), MaterialStore.new(2.0)]
var bucket: MaterialStore = buckets[0]          ## the one in use: main.gd points this at the selected bucket
var hopper := MaterialStore.new(HOPPER_CAPACITY)
var sold := MaterialStore.new(1.0e12)
var barrow := MaterialStore.new(BARROW_CAPACITY)
var dumper := MaterialStore.new(Dumper.SPEC["capacity"])
var digger := MaterialStore.new(Digger.SPEC["capacity"])

func _init() -> void:
	apply()

func value(key: String) -> float:
	return UPGRADES[key]["values"][levels[key]]

## Next price in dollars, or -1 at the top level.
func cost(key: String) -> int:
	var costs: Array = UPGRADES[key]["costs"]
	return costs[levels[key]] if levels[key] < costs.size() else -1

func buy(key: String) -> bool:
	var c := cost(key)
	if c < 0 or money + 1e-9 < c:
		return false
	money -= c
	levels[key] += 1
	apply()
	return true

func apply() -> void:
	hand.capacity = value("shovel")
	for b in buckets:
		b.capacity = value("bucket")

## The hopper works through what is in it. Returns the dollars earned this step.
func sell(dt: float) -> float:
	var part := hopper.move_to(sold, value("selling") * dt)
	var earned := 0.0
	for m in part.size():
		earned += part[m] * PRICES[m]
	money += earned
	return earned

func to_dict() -> Dictionary:
	return {"money": money, "levels": levels, "hand": Array(hand.amounts), "bucket": Array(buckets[0].amounts), "buckets": buckets.map(func(b: MaterialStore) -> Array: return Array(b.amounts)),
		"hopper": Array(hopper.amounts), "sold": Array(sold.amounts), "barrow": Array(barrow.amounts), "dumper": Array(dumper.amounts), "digger": Array(digger.amounts)}

func from_dict(d: Dictionary) -> void:
	for k in ["hand", "bucket", "hopper", "sold"]:
		while (d[k] as Array).size() < 6:
			d[k].append(0.0)     # a save from before topsoil or aggregate
	money = d["money"]
	for k in levels:
		levels[k] = int(d["levels"][k])
	hand.amounts = PackedFloat64Array(d["hand"])
	buckets[0].amounts = PackedFloat64Array(d["bucket"])
	if d.has("buckets"):
		for i in mini(buckets.size(), (d["buckets"] as Array).size()):
			buckets[i].amounts = PackedFloat64Array(d["buckets"][i])
	hopper.amounts = PackedFloat64Array(d["hopper"])
	sold.amounts = PackedFloat64Array(d["sold"])
	if d.has("dumper"):
		dumper.amounts = PackedFloat64Array(d["dumper"])
	if d.has("digger"):
		digger.amounts = PackedFloat64Array(d["digger"])
	if d.has("barrow"):
		barrow.amounts = PackedFloat64Array(d["barrow"])
	for s: MaterialStore in [hand, hopper, sold, dumper, digger, barrow] + buckets:
		s._fit(6)
	apply()
