class_name DigTool
extends RefCounted
## One digging implement: a brush shape, a size, a speed, and how well it bites each material. A drill or an excavator bucket is
## another DigTool with its own shape and numbers.

enum Shape { SCOOP, SPIKE, BOX, BLADE }

var name := ""
var shape := Shape.SCOOP
var radius := 0.55            ## metres (BOX: half-width)
var strength := 1.0           ## multiplier on speed
var speed := 14.0             ## voxels of surface movement per second on a material with power 1
var interval := 0.033         ## seconds between bites while the button is held
var power: PackedFloat32Array ## per Geology material; 0 = cannot dig it

func _init(n: String, s: Shape, r: float, v: float, every: float, p: Array) -> void:
	name = n
	shape = s
	radius = r
	speed = v
	interval = every
	power = PackedFloat32Array(p)

## Signed distance (metres) from the brush surface; `offset` is from the brush centre, `basis` is the direction it is swung in.
func distance(offset: Vector3, basis: Basis) -> float:
	var q := offset * basis     # into brush space
	match shape:
		Shape.SCOOP:            # a wide, shallow blade
			return (q / Vector3(1.0, 0.72, 1.0)).length() * 0.85 - radius * 0.85
		Shape.SPIKE:            # an octahedron: angular bites
			q = q.abs()
			return (q.x + q.y + q.z - radius * 1.35) * 0.577
		_:
			q = q.abs() - Vector3(radius, radius * 0.6, radius * 0.8)
			return q.max(Vector3.ZERO).length() + minf(maxf(q.x, maxf(q.y, q.z)), 0.0)

## How far from its centre the brush can possibly reach.
func reach_radius() -> float:
	match shape:
		Shape.SCOOP:
			return radius
		Shape.SPIKE:
			return radius * 1.35
		_:
			return radius * 1.42

static func shovel() -> DigTool:
	return DigTool.new("Shovel", Shape.SCOOP, 0.6, 15.0, 0.033, [1.0, 0.55, 0.0, 0.0, 1.0])

## Not a brush at all: see Excavator.skim(). Soft ground only, like the shovel.
static func rake() -> DigTool:
	return DigTool.new("Rake", Shape.BLADE, 0.5, 0.0, 0.1, [1.0, 0.45, 0.0, 0.0, 1.0])

static func pickaxe() -> DigTool:
	return DigTool.new("Pickaxe", Shape.SPIKE, 0.42, 13.0, 0.2, [0.4, 0.7, 0.5, 0.6, 0.4])
