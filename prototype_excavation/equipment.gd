class_name Equipment
extends Node3D
## The tools in the player's hands and how they move. Purely what you see: digging happens in main.strike() whatever these do.
## Models are in equipment/ (handle along +Y from the grip, working end toward -Z).

enum { SHOVEL, PICKAXE, RAKE, SURVEY }
const NAMES := ["Shovel", "Pickaxe", "Leveling rake", "Survey level"]
const SCOOP_TIME := 0.55
const STRIKE_TIME := 0.34

var shovels: Array[Node3D] = []      ## [pointed, industrial]
var picks: Array[Node3D] = []        ## [worn, reinforced, steel]
var rake: Node3D
var stake: Node3D
var holders: Array[Node3D] = []
var piles: Array[Pile] = []
var current := SHOVEL
var tiers := [0, 0]

var scoop := 0.0          ## 0..1 through one scoop
var strike_time := 1.0    ## 0..1 through one pick strike
var stroke := 0.0
var bob := 0.0

static func fill_sizes() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://equipment/equipment.json"))

static func model(name: String) -> Node3D:
	var n := (load("res://equipment/%s.glb" % name) as PackedScene).instantiate() as Node3D
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

func _ready() -> void:
	for i in 4:
		var h := Node3D.new()
		add_child(h)
		holders.append(h)
	var sizes := fill_sizes()
	for name in ["shovel_pointed", "shovel_square"]:
		var s := model(name)
		s.rotation.x = -PI * 0.5             # laid forward, the dish up
		holders[SHOVEL].add_child(s)
		var pile := Pile.new(float(sizes[name]["fill_radius"]), 0.075)
		(s.find_child("LoadPoint", true, false) as Node3D).add_child(pile)
		pile.rotation.x = PI * 0.5
		piles.append(pile)
		shovels.append(s)
	for name in ["pickaxe", "pickaxe_reinforced", "pickaxe_steel"]:
		var p := model(name)
		holders[PICKAXE].add_child(p)
		picks.append(p)
	rake = model("rake")
	rake.top_level = true                    # it is placed in the world, so its head really meets the ground
	holders[RAKE].add_child(rake)
	stake = model("stake_orange")
	stake.rotation = Vector3(-0.5, 0.0, 0.2)
	holders[SURVEY].add_child(stake)

## A bite has just been taken with the pickaxe.
func struck() -> void:
	strike_time = 0.0

## Upgrades change which model is carried (looks only; the numbers live in Economy).
func set_tiers(shovel_level: int, speed_level: int) -> void:
	tiers = [1 if shovel_level >= 3 else 0, 2 if speed_level >= 4 else (1 if speed_level >= 2 else 0)]

func animate(delta: float, working: bool, tip: float, load: MaterialStore, ground: Variant, walking: float, contact := Callable()) -> void:
	for i in 4:
		holders[i].visible = i == current
	for i in shovels.size():
		shovels[i].visible = i == tiers[0]
	for i in picks.size():
		picks[i].visible = i == tiers[1]
	bob = fmod(bob + delta * (2.0 + walking * 7.0), TAU)
	var sway := Vector3(cos(bob * 0.5) * 0.004, sin(bob) * (0.003 + 0.008 * walking), 0.0)
	rake.visible = current == RAKE
	if current == SHOVEL:
		_shovel(delta, working, tip, load, sway)
	elif current == PICKAXE:
		_pickaxe(delta, sway)
	elif current == RAKE:
		_rake(delta, working, ground, contact)
	else:
		holders[SURVEY].scale = Vector3.ONE * 0.6
		holders[SURVEY].position = Vector3(0.42, -0.42, -0.85) + sway

## Stab into the ground, lever back, lift the load, settle. Tipping rolls the blade over.
func _shovel(delta: float, working: bool, tip: float, load: MaterialStore, sway: Vector3) -> void:
	if working:
		scoop = fmod(scoop + delta / SCOOP_TIME, 1.0)
	elif scoop > 0.0:
		scoop = scoop + delta / SCOOP_TIME * 1.6
		if scoop >= 1.0:
			scoop = 0.0
	# [time, position, pitch]
	var keys := [[0.0, Vector3.ZERO, 0.0], [0.24, Vector3(-0.05, -0.08, -0.26), -0.34], [0.45, Vector3(-0.04, -0.1, -0.22), -0.12],
		[0.7, Vector3(-0.03, 0.08, -0.04), 0.3], [1.0, Vector3.ZERO, 0.0]]
	var at := Vector3.ZERO
	var pitch := 0.0
	for i in keys.size() - 1:
		if scoop >= keys[i][0] and scoop <= keys[i + 1][0]:
			var t: float = smoothstep(keys[i][0], keys[i + 1][0], scoop)
			at = (keys[i][1] as Vector3).lerp(keys[i + 1][1], t)
			pitch = lerpf(keys[i][2], keys[i + 1][2], t)
	var h := holders[SHOVEL]
	h.position = Vector3(0.27, -0.33, -0.22) + at + sway + Vector3(-0.14, 0.1, -0.05) * tip
	h.rotation = Vector3(-0.1 + pitch - 0.25 * tip, 0.18 + 0.3 * tip, 0.0)
	shovels[tiers[0]].rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	shovels[tiers[0]].rotate_object_local(Vector3.UP, 1.9 * tip)     # rolls about its own shaft
	var pile := piles[tiers[0]]
	pile.show_mix(load)
	pile.scale = Vector3.ONE * (0.5 + 0.7 * load.fraction())

## Raised, driven down hard so the point lands with the bite, then dragged back up.
func _pickaxe(delta: float, sway: Vector3) -> void:
	strike_time = minf(1.0, strike_time + delta / STRIKE_TIME)
	var angle := -0.35
	var push := 0.0
	if strike_time < 0.22:
		var t := strike_time / 0.22
		angle = lerpf(0.35, -1.45, t * t)
		push = t
	elif strike_time < 0.34:
		angle = -1.45 + sin((strike_time - 0.22) / 0.12 * PI) * 0.09      # it bites and jars
		push = 1.0
	elif strike_time < 1.0:
		var t := smoothstep(0.34, 1.0, strike_time)
		angle = lerpf(-1.45, -0.35, t)
		push = 1.0 - t
	var h := holders[PICKAXE]
	h.scale = Vector3.ONE * 0.78
	h.position = Vector3(0.36, -0.46, -0.58) + sway + Vector3(-0.08, 0.04, -0.16) * push
	h.rotation = Vector3(angle, 0.22 - 0.12 * push, -0.12 * (1.0 - push))
	h.scale = Vector3.ONE * 0.78

## The teeth ride on the ground under the head, drawn toward the player and pushed out again.
func _rake(delta: float, working: bool, ground: Variant, contact: Callable) -> void:
	var cam := get_parent() as Camera3D
	if working:
		stroke = fmod(stroke + delta / 0.7, 1.0)
	var flat := -cam.global_basis.z
	flat.y = 0.0
	flat = flat.normalized()
	var head: Vector3 = ground if ground != null else cam.global_position + flat * 1.4 + Vector3.DOWN * 1.1
	head += flat * sin(stroke * TAU) * 0.32
	var side := flat.cross(Vector3.UP)
	var lean := 0.0
	if ground != null and contact.is_valid():
		head.y = contact.call(head.x, head.z)
		var left: float = contact.call(head.x - side.x * 0.25, head.z - side.z * 0.25)
		var right: float = contact.call(head.x + side.x * 0.25, head.z + side.z * 0.25)
		lean = clampf(atan2(right - left, 0.5), -0.4, 0.4)
	if working and cos(stroke * TAU) > 0.0:
		head.y += 0.05 * cos(stroke * TAU)        # skates out lifted, drags back biting
	var grip := cam.global_transform * Vector3(0.24, -0.42, -0.3)
	var up := (head - grip).normalized()
	var back := (Vector3.UP - up * up.y).normalized()      # teeth are at -Z: down
	var basis := Basis(up.cross(back).normalized(), up, back)
	basis = Basis(flat, lean) * basis
	var tip := (rake.find_child("Tip", true, false) as Node3D).position
	rake.global_transform = Transform3D(basis, head - basis * tip)
