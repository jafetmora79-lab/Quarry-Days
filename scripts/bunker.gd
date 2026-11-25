extends Node3D
class_name Bunker
## The secret in the land: a cold-war family shelter the first owner, Samuel Harlan, buried in the forest on what is now your property. Out in the woods a patch of ground
## rings hollow under your boots (the footstep sound changes). A low mound of snow and roots lies over it: dig it away with the shovel and a rusted hatch shows. Below is a
## concrete room, cold and dark, lit only by your lantern: bunks, shelves of old jars, a radio, notes and photographs, and a dead generator. The generator needs parts from the tool
## shop (they appear there once you have found the hatch) and fuel from a jerry can; run it and the room has light, heat and the radio, and it is a second shelter in a blizzard.
## The notes tell the story, a gentle one, and the last of them only comes once the lights are on.
##
## The room is built straight under the hatch, so the minimap and the map stay honest; you go down the ladder by teleporting, and the room has its own sealed light.

const DEPTH := 9.0                              ## floor this far below the surface at the hatch
const ROOM := Vector3(6.0, 2.8, 9.0)
const PATCH_R := 2.6                            ## the hollow-sounding ground
const MOUND_HP := 60.0
const BURN_PER_HOUR := 2.0                      ## litres of fuel a running generator uses per game hour
const CAN_LITRES := 8.0

const NOTES := [
	{"name": "Name plate", "need": "", "lines": ["Property of S. Harlan. Built 1962. Fed, warm and dry for a family of four.", "If you are reading this, the sky stayed quiet and I am glad."]},
	{"name": "Ledger", "need": "", "lines": ["Ruth counted every jar: forty of peaches, thirty of beans, twelve blankets, one radio.", "She hoped we would never open them. We never did."]},
	{"name": "Photograph", "need": "trust", "lines": ["Two children grinning on the hatch. On the back: Anne and Thomas, 1963.", "Thomas. The man at the diner was a boy here once."]},
	{"name": "Samuel's last page", "need": "power", "lines": ["The generator hums again. Good. Then someone kept the lamp lit.", "I sold the land cheap because a shelter needs a keeper, not a buyer. Thank you. S.H."]},
]

var game
var site := Vector3.ZERO                         ## the hatch, on the surface
var stage := 0                                   ## 0 buried, 1 dug out (the hatch is there)
var mound_hp := MOUND_HP
var inside := false
var parts_fitted := false
var fuel := 0.0
var gen_on := false
var story_done := false
var notes_read: Array[int] = []
var hatch_open_once := false
var stash_firewood := 0                         ## wood kept in the shelter (safe from a collapse)
var stash_logs := 0
var bunk_pos := Vector3.ZERO
var _mound: StaticBody3D
var _hatch: StaticBody3D
var _room: Node3D
var _lamps: Array[OmniLight3D] = []
var _lantern: OmniLight3D
var _gen_snd: AudioStreamPlayer3D
var _last_minutes := -1.0
var _return_pos := Vector3.ZERO

func setup(g) -> void:
	game = g
	name = "Bunker"
	g.add_child(self)
	site = _find_site()
	_build_surface()
	_build_room()

## A level, clear spot on your own land, well off the road and away from the cabin, town and yard. Deterministic.
func _find_site() -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1962
	var best := Vector3.INF
	for tries in 900:
		var x := rng.randf_range(-260.0, 260.0)
		var z := rng.randf_range(-330.0, 100.0)
		var p := Vector2(x, z)
		var dc := p.length()
		if dc < 110.0 or dc > 300.0:
			continue
		if game.road_distance(p) < 35.0 or game.in_yard(p) or game.in_town(p, 20.0):
			continue
		if game.tree_near(p, 3.5) or not game.on_own_land(Vector3(x, 0.0, z)):
			continue
		var h0: float = game.ground_at(x, z)
		var flat := true
		for o in [Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
			if absf(float(game.ground_at(x + o.x, z + o.y)) - h0) > 0.9:
				flat = false
		if not flat:
			continue
		return Vector3(x, h0, z)
	return Vector3(-120.0, game.ground_at(-120.0, -200.0), -200.0)

func _mat(c: Color, rough: float = 0.9) -> StandardMaterial3D:
	return Kit.mat(c, rough)

func _surface_y() -> float:
	return site.y

func _build_surface() -> void:
	# the mound: a low heap of snow, roots and old needles over the hatch
	_mound = StaticBody3D.new()
	_mound.add_to_group("mound")
	_mound.position = site
	add_child(_mound)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 8
	sm.rings = 4
	mi.mesh = sm
	mi.scale = Vector3(2.0, 0.6, 2.0)
	mi.position.y = -0.1
	mi.material_override = _mat(Color(0.93, 0.95, 1.0))
	_mound.add_child(mi)
	for i in 5:
		var a := float(i) / 5.0 * TAU + 0.4
		var root := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.03
		cm.bottom_radius = 0.06
		cm.height = 1.1
		root.mesh = cm
		root.material_override = _mat(Color(0.3, 0.22, 0.15))
		root.position = Vector3(cos(a) * 0.8, 0.28, sin(a) * 0.8)
		root.rotation = Vector3(0.9 * cos(a), 0.0, -0.9 * sin(a))
		_mound.add_child(root)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.4
	cs.shape = sh
	cs.position.y = -0.4
	_mound.add_child(cs)
	# the hatch itself: a rusted steel door in a concrete frame, flush with the ground
	_hatch = StaticBody3D.new()
	_hatch.add_to_group("hatch")
	_hatch.position = site + Vector3(0, 0.05, 0)
	add_child(_hatch)
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(1.7, 0.16, 1.7)
	frame.mesh = fm
	frame.material_override = _mat(Color(0.5, 0.5, 0.52))
	_hatch.add_child(frame)
	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(1.3, 0.1, 1.3)
	door.mesh = dm
	door.material_override = _mat(Color(0.3, 0.17, 0.12), 0.8)
	door.position.y = 0.1
	_hatch.add_child(door)
	var wheel := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.16
	tm.outer_radius = 0.22
	wheel.mesh = tm
	wheel.material_override = _mat(Color(0.35, 0.2, 0.14), 0.6)
	wheel.position.y = 0.2
	_hatch.add_child(wheel)
	var hs := CollisionShape3D.new()
	var hb := BoxShape3D.new()
	hb.size = Vector3(1.7, 0.4, 1.7)
	hs.shape = hb
	hs.position.y = 0.05
	_hatch.add_child(hs)
	_set_revealed(false)

func _set_revealed(on: bool) -> void:
	_hatch.visible = on
	for c in _hatch.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = not on
	_mound.visible = not on
	for c in _mound.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = on

func _box(parent: Node3D, pos: Vector3, size: Vector3, col: Color, solid: bool = true) -> StaticBody3D:
	return Kit.box(parent, pos, size, col, solid)

## The room under the hatch: concrete, a ladder, bunks, shelves, a table with the radio, and the dead generator against the far wall.
func _build_room() -> void:
	_room = Node3D.new()
	_room.name = "Room"
	var fy := site.y - DEPTH
	_room.position = Vector3(site.x, fy, site.z)
	add_child(_room)
	var w := ROOM.x
	var h := ROOM.y
	var l := ROOM.z
	var conc := Color(0.5, 0.5, 0.52)
	var conc2 := Color(0.43, 0.43, 0.46)
	_box(_room, Vector3(0, -0.2, 0), Vector3(w + 1.0, 0.4, l + 1.0), Color(0.36, 0.36, 0.38))           ## floor
	_box(_room, Vector3(0, h + 0.2, 0), Vector3(w + 1.0, 0.4, l + 1.0), conc2)                          ## ceiling
	_box(_room, Vector3(-w * 0.5 - 0.2, h * 0.5, 0), Vector3(0.4, h, l + 1.0), conc)
	_box(_room, Vector3(w * 0.5 + 0.2, h * 0.5, 0), Vector3(0.4, h, l + 1.0), conc)
	_box(_room, Vector3(0, h * 0.5, -l * 0.5 - 0.2), Vector3(w + 1.0, h, 0.4), conc)
	_box(_room, Vector3(0, h * 0.5, l * 0.5 + 0.2), Vector3(w + 1.0, h, 0.4), conc)
	for i in 3:                                                                                          ## ceiling beams and pipes
		_box(_room, Vector3(0, h - 0.12, -3.0 + i * 3.0), Vector3(w, 0.24, 0.3), conc2, false)
	_box(_room, Vector3(-2.7, h - 0.35, 0), Vector3(0.12, 0.12, l), Color(0.3, 0.32, 0.34), false)
	_box(_room, Vector3(-2.45, h - 0.35, 0), Vector3(0.08, 0.08, l), Color(0.45, 0.3, 0.2), false)
	# the shaft and ladder at the north end, up to the hatch
	var shaft_h := DEPTH - h
	for sx in [-0.7, 0.7]:
		_box(_room, Vector3(sx, h + shaft_h * 0.5, -l * 0.5 + 0.5), Vector3(0.1, shaft_h, 1.4), conc, false)
	for sz in [-0.7, 0.7]:
		_box(_room, Vector3(0, h + shaft_h * 0.5, -l * 0.5 + 0.5 + sz), Vector3(1.4, shaft_h, 0.1), conc, false)
	var rails := Color(0.4, 0.28, 0.2)
	for sx in [-0.3, 0.3]:
		_box(_room, Vector3(sx, (h + shaft_h) * 0.5, -l * 0.5 + 0.12), Vector3(0.06, h + shaft_h, 0.06), rails, false)
	for i in 14:
		_box(_room, Vector3(0, 0.3 + i * 0.5, -l * 0.5 + 0.12), Vector3(0.6, 0.05, 0.05), rails, false)
	var ladder := _box(_room, Vector3(0, h * 0.5, -l * 0.5 + 0.35), Vector3(1.2, h, 0.5), conc, false)
	ladder.add_to_group("bunker_ladder")
	var lcs := CollisionShape3D.new()
	var lsh := BoxShape3D.new()
	lsh.size = Vector3(1.2, h, 0.5)
	lcs.shape = lsh
	ladder.add_child(lcs)
	# bunks along the west wall
	var wood := Color(0.42, 0.3, 0.2)
	for k in 2:
		_box(_room, Vector3(-w * 0.5 + 0.55, 0.45 + k * 1.0, 1.3), Vector3(1.0, 0.1, 2.1), wood)
		_box(_room, Vector3(-w * 0.5 + 0.55, 0.58 + k * 1.0, 1.3), Vector3(0.95, 0.12, 2.0), Color(0.45, 0.5, 0.42) if k == 0 else Color(0.5, 0.42, 0.4), false)
	for pz in [0.3, 2.3]:
		for py in [0.0]:
			_box(_room, Vector3(-w * 0.5 + 0.1, 1.0, pz), Vector3(0.1, 2.0, 0.1), wood, false)
	var sleeper := Kit.box(_room, Vector3(-w * 0.5 + 0.55, 0.62, 1.3), Vector3(1.0, 0.3, 2.1), Color(0.45, 0.5, 0.42), false)
	sleeper.add_to_group("bed")
	var scs := CollisionShape3D.new()
	var ssh := BoxShape3D.new()
	ssh.size = Vector3(1.0, 0.5, 2.1)
	scs.shape = ssh
	sleeper.add_child(scs)
	bunk_pos = Vector3(-w * 0.5 + 1.5, 0.0, 1.3)
	# shelves with jars and crates along the east wall
	for k in 3:
		_box(_room, Vector3(w * 0.5 - 0.35, 0.5 + k * 0.7, 0.8), Vector3(0.5, 0.06, 3.4), wood)
	var jar_cols := [Color(0.8, 0.5, 0.25), Color(0.6, 0.2, 0.2), Color(0.5, 0.6, 0.3), Color(0.85, 0.75, 0.4)]
	for k in 3:
		for j in 8:
			_box(_room, Vector3(w * 0.5 - 0.35, 0.65 + k * 0.7, -0.7 + j * 0.42), Vector3(0.18, 0.22, 0.18), jar_cols[(j + k) % 4], false)
	var stash_box := _box(_room, Vector3(w * 0.5 - 0.5, 0.3, 3.3), Vector3(0.8, 0.6, 0.8), Color(0.5, 0.4, 0.28))             ## crates
	stash_box.add_to_group("stash")
	# the workbench with a bench saw, in the south-west corner (it needs the generator)
	var bench := _box(_room, Vector3(-2.0, 0.45, 3.5), Vector3(1.4, 0.9, 0.8), Color(0.42, 0.3, 0.2))
	bench.add_to_group("bench")
	_box(_room, Vector3(-2.0, 0.93, 3.5), Vector3(1.5, 0.08, 0.9), Color(0.55, 0.4, 0.26), false)
	var blade := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.22
	bm.bottom_radius = 0.22
	bm.height = 0.02
	blade.mesh = bm
	blade.material_override = _mat(Color(0.7, 0.72, 0.76), 0.4)
	blade.rotation_degrees.z = 90.0
	blade.position = Vector3(-2.0, 1.12, 3.5)
	_room.add_child(blade)
	_box(_room, Vector3(-2.0, 1.0, 3.5), Vector3(0.1, 0.2, 0.3), Color(0.25, 0.25, 0.28), false)
	_box(_room, Vector3(w * 0.5 - 0.5, 0.8, 3.3), Vector3(0.6, 0.4, 0.6), Color(0.45, 0.36, 0.24))
	# a table with the radio and the photograph
	_box(_room, Vector3(-1.2, 0.75, -1.0), Vector3(1.4, 0.07, 0.8), wood)
	for sx in [-0.6, 0.6]:
		for sz in [-0.3, 0.3]:
			_box(_room, Vector3(-1.2 + sx, 0.37, -1.0 + sz), Vector3(0.07, 0.74, 0.07), wood, false)
	_box(_room, Vector3(-1.5, 0.9, -1.0), Vector3(0.4, 0.24, 0.2), Color(0.3, 0.25, 0.2), false)             ## radio
	_box(_room, Vector3(-1.5, 0.93, -0.89), Vector3(0.14, 0.1, 0.02), Color(0.7, 0.6, 0.3), false)
	# the notes (small papers you can read)
	_note(0, Vector3(-w * 0.5 + 0.55, 1.2, 1.3))
	_note(1, Vector3(w * 0.5 - 0.35, 1.2, 1.2))
	_note(2, Vector3(-0.9, 0.8, -1.0))
	_note(3, Vector3(0.2, 1.6, l * 0.5 - 0.08))
	# the generator at the south end
	var gen := _box(_room, Vector3(0, 0.45, l * 0.5 - 1.0), Vector3(1.5, 0.9, 0.8), Color(0.35, 0.4, 0.3))
	gen.add_to_group("generator")
	_box(_room, Vector3(0, 0.95, l * 0.5 - 1.0), Vector3(1.0, 0.1, 0.6), Color(0.5, 0.2, 0.15), false)
	_box(_room, Vector3(0.5, 1.3, l * 0.5 - 1.1), Vector3(0.12, 0.7, 0.12), Color(0.25, 0.25, 0.27), false)  ## exhaust
	_box(_room, Vector3(-0.6, 0.25, l * 0.5 - 1.5), Vector3(0.3, 0.4, 0.3), Color(0.7, 0.15, 0.12), false)   ## fuel drum
	# the lamps: dark until the generator runs
	for z in [-2.5, 1.0, 3.5]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, h - 0.3, z)
		lamp.light_color = Color(1.0, 0.86, 0.62)
		lamp.omni_range = 7.5
		lamp.light_energy = 0.0
		lamp.shadow_enabled = false
		_room.add_child(lamp)
		_lamps.append(lamp)
		_box(_room, Vector3(0, h - 0.16, z), Vector3(0.3, 0.1, 0.3), Color(0.9, 0.85, 0.6), false)
	# a ladder-end light shaft is not needed: the room is sealed
	var gs: AudioStreamWAV = null
	if ResourceLoader.exists("res://assets/audio/generator_loop.wav"):
		gs = load("res://assets/audio/generator_loop.wav") as AudioStreamWAV
	if gs != null:
		var w2 := gs.duplicate() as AudioStreamWAV
		w2.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w2.loop_begin = 0
		w2.loop_end = w2.data.size() / 2
		_gen_snd = AudioStreamPlayer3D.new()
		_gen_snd.stream = w2
		_gen_snd.bus = "SFX"
		_gen_snd.unit_size = 3.0
		_gen_snd.max_distance = 18.0
		_gen_snd.volume_db = -80.0
		_gen_snd.position = Vector3(0, 0.8, l * 0.5 - 1.0)
		_room.add_child(_gen_snd)
		_gen_snd.play()

func _note(idx: int, at: Vector3) -> void:
	var n := Kit.box(_room, at, Vector3(0.24, 0.02, 0.18), Color(0.92, 0.88, 0.74), false)
	n.add_to_group("note")
	n.set_meta("idx", idx)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.5, 0.3, 0.4)
	cs.shape = sh
	n.add_child(cs)

# ---- state --------------------------------------------------------------------------------------------------------------------

func on_patch(p: Vector3) -> bool:
	return not inside and Vector2(p.x - site.x, p.z - site.z).length() < PATCH_R

func powered() -> bool:
	return gen_on and fuel > 0.0

func room_floor_y() -> float:
	return site.y - DEPTH

## Swing of the shovel at the mound. Four or five strokes clear it.
func dig() -> String:
	if stage >= 1:
		return "done"
	if not game.econ.has("shovel"):
		game.hud.say("A hump of snow and roots. Something hard underneath. You need a shovel.")
		return "no_shovel"
	if not game.s.spend_stamina(4.0):
		game.hud.say("Too tired to dig. Catch your breath.")
		return "tired"
	mound_hp -= 15.0
	_mound.scale = Vector3(1.0, clampf(mound_hp / MOUND_HP, 0.25, 1.0), 1.0)
	if mound_hp > 0.0:
		return "dug"
	reveal()
	return "revealed"

func reveal() -> void:
	stage = 1
	mound_hp = 0.0
	_set_revealed(true)
	game.econ.owned["found_shelter"] = true
	game.hud.say("Under the snow: a rusted steel hatch with a wheel. Someone built this to be hidden.")
	var lm := {"pos": Vector2(site.x, site.z), "col": Color(0.95, 0.75, 0.3), "name": "Shelter"}
	var known := false
	for e: Dictionary in game.landmarks:
		if String(e.get("name", "")) == "Shelter":
			known = true
	if not known:
		game.landmarks.append(lm)

## Down the hatch into the room (a lantern lights the way until the generator runs).
func enter() -> String:
	if stage < 1 or inside:
		return "no"
	_return_pos = game.player.global_position
	inside = true
	game.player.global_position = Vector3(site.x, room_floor_y() + 1.1, site.z - ROOM.z * 0.5 + 1.8)
	game.player.velocity = Vector3.ZERO
	game.player.rotation.y = 0.0
	_set_lantern(true)
	game._update_sky()
	if game.audio != null and not hatch_open_once:
		game.audio.hatch()
	hatch_open_once = true
	game.hud.say("A ladder down into the dark. Cold, still air. The room smells of old paper and iron.")
	return "in"

func leave() -> String:
	if not inside:
		return "no"
	inside = false
	game.player.global_position = Vector3(site.x + 1.6, site.y + 0.6, site.z)
	game.player.velocity = Vector3.ZERO
	_set_lantern(false)
	game._update_sky()
	return "out"

func _set_lantern(on: bool) -> void:
	if on and _lantern == null:
		_lantern = OmniLight3D.new()
		_lantern.light_color = Color(1.0, 0.78, 0.5)
		_lantern.omni_range = 6.5
		_lantern.shadow_enabled = false
		game.player.cam.add_child(_lantern)
	if _lantern != null:
		_lantern.light_energy = 0.9 if on and not powered() else 0.0

func read_note(idx: int) -> String:
	var n: Dictionary = NOTES[clampi(idx, 0, NOTES.size() - 1)]
	var need := String(n["need"])
	if need == "trust" and game.econ.trust < 2:
		game.hud.say("A photograph, faded almost white. You can't make out the faces yet.")
		return "faded"
	if need == "power" and not powered():
		game.hud.say("A page too dark to read down here. You need light.")
		return "dark"
	if not notes_read.has(idx):
		notes_read.append(idx)
	game.hud.say("%s: %s" % [n["name"], (n["lines"] as Array)[0]])
	var rest: Array = (n["lines"] as Array).slice(1)
	for k in rest.size():
		get_tree().create_timer(4.6 * float(k + 1)).timeout.connect(func() -> void:
			if is_instance_valid(game) and inside:
				game.hud.say(String(rest[k])))
	if idx == 3 and not story_done:
		story_done = true
		game.econ.owned["shelter_story"] = true
		get_tree().create_timer(9.5).timeout.connect(func() -> void:
			if is_instance_valid(game):
				game.hud.say("The Harlan shelter is lit again. The mountain is yours now, and winter goes on."))
	return "read"

## E on the stash crate: put the wood you carry away, or take it back.
func use_stash() -> String:
	var g = game
	if g.firewood > 0 or g.logs_carried > 0:
		var fw := mini(g.firewood, 60 - stash_firewood)
		var lg := mini(g.logs_carried, 40 - stash_logs)
		if fw <= 0 and lg <= 0:
			g.hud.say("The stash is full.")
			return "full"
		stash_firewood += fw
		stash_logs += lg
		g.firewood -= fw
		g.logs_carried -= lg
		g.hud.firewood = g.firewood
		g.hud.logs = g.logs_carried
		g.hud.say("Stored %d firewood and %d logs. The stash holds %d firewood, %d logs, safe even if you collapse." % [fw, lg, stash_firewood, stash_logs])
		return "stored"
	if stash_firewood <= 0 and stash_logs <= 0:
		g.hud.say("The stash is empty. Store wood here and it is safe from a collapse.")
		return "empty"
	var tf := mini(stash_firewood, g.econ.firewood_cap() - g.firewood)
	var tl := mini(stash_logs, g.econ.log_cap() - g.logs_carried)
	if tf <= 0 and tl <= 0:
		g.hud.say("Your hands are full.")
		return "hands"
	stash_firewood -= tf
	stash_logs -= tl
	g.firewood += tf
	g.logs_carried += tl
	g.hud.firewood = g.firewood
	g.hud.logs = g.logs_carried
	g.hud.say("Took %d firewood and %d logs from the stash." % [tf, tl])
	return "taken"

## E at the workbench: the bench saw turns every log you carry into three pieces of firewood. It needs the generator.
func use_bench() -> String:
	var g = game
	if not powered():
		g.hud.say("The bench saw is dead. Start the generator.")
		return "dead"
	if g.logs_carried <= 0:
		g.hud.say("Bring logs and the saw cuts them into firewood.")
		return "nologs"
	var room_left: int = g.econ.firewood_cap() - g.firewood
	var logs_used := mini(g.logs_carried, room_left / 3)
	if logs_used <= 0:
		g.hud.say("Your arms are full of firewood.")
		return "full"
	g.logs_carried -= logs_used
	g.firewood += logs_used * 3
	g.hud.firewood = g.firewood
	g.hud.logs = g.logs_carried
	g.hud.say("The saw whines through %d logs: %d pieces of firewood." % [logs_used, logs_used * 3])
	return "sawed"

## After a collapse near the shelter you wake on the old bunk (cold and dark unless the generator runs).
func wake_here() -> void:
	inside = true
	game.player.global_position = Vector3(site.x + bunk_pos.x, room_floor_y() + 1.1, site.z + bunk_pos.z)
	game.player.velocity = Vector3.ZERO
	_set_lantern(true)
	game._update_sky()

func near_generator() -> bool:
	if not inside:
		return false
	var gp := _room.global_position + Vector3(0, 0, ROOM.z * 0.5 - 1.0)
	return Vector2(game.player.global_position.x - gp.x, game.player.global_position.z - gp.z).length() < 3.2

## The generator: needs the parts, then fuel; E starts or stops it.
func use_generator() -> String:
	if not parts_fitted:
		if game.econ.has("genparts"):
			parts_fitted = true
			game.hud.say("You fit the new belt, plugs and carburettor. It needs fuel: press R with a jerry can.")
			return "fitted"
		game.hud.say("A rusted generator, seized. It needs parts: a belt, plugs, a carburettor. Pinecrest's tool shop may have them.")
		return "parts"
	if gen_on:
		gen_on = false
		_apply_power()
		game.hud.say("You shut the generator down.")
		return "off"
	if fuel <= 0.0:
		game.hud.say("The tank is dry. Press R with a jerry can to fill it.")
		return "dry"
	gen_on = true
	_last_minutes = game.s.minutes
	if game.audio != null:
		game.audio.generator_start()
	_apply_power()
	game.hud.say("It coughs, catches, and the lamps come up. Warm, yellow light.")
	return "on"

func pour(litres: float = CAN_LITRES) -> String:
	if not parts_fitted:
		game.hud.say("Fit the parts first.")
		return "parts"
	if game.econ.jerry <= 0:
		game.hud.say("You have no jerry can. The pumps in Pinecrest sell them.")
		return "none"
	if fuel > 40.0 - litres:
		game.hud.say("The tank is full.")
		return "full"
	game.econ.jerry -= 1
	fuel = minf(40.0, fuel + litres)
	game.hud.say("Poured in a can. The generator has %d litres." % int(fuel))
	return "poured"

func _apply_power() -> void:
	var on := powered()
	for l in _lamps:
		l.light_energy = 1.6 if on else 0.0
	if _gen_snd != null:
		_gen_snd.volume_db = -6.0 if on else -80.0
	if inside:
		_set_lantern(true)
		game._update_sky()

func step(delta: float) -> void:
	if game == null or game.s == null:
		return
	var m: float = game.s.minutes
	if _last_minutes < 0.0:
		_last_minutes = m
	var dm := maxf(0.0, m - _last_minutes)
	_last_minutes = m
	if gen_on and dm > 0.0:
		fuel = maxf(0.0, fuel - dm / 60.0 * BURN_PER_HOUR)
		if fuel <= 0.0:
			gen_on = false
			_apply_power()
			if inside:
				game.hud.say("The generator coughs and dies. The lamps fade.")

func _process(delta: float) -> void:
	step(delta)

func to_dict() -> Dictionary:
	return {"stage": stage, "hp": mound_hp, "parts": parts_fitted, "fuel": fuel, "on": gen_on, "notes": notes_read, "story": story_done, "stash_fw": stash_firewood, "stash_lg": stash_logs}

func from_dict(d: Dictionary) -> void:
	mound_hp = float(d.get("hp", MOUND_HP))
	parts_fitted = bool(d.get("parts", false))
	fuel = float(d.get("fuel", 0.0))
	gen_on = bool(d.get("on", false)) and fuel > 0.0
	story_done = bool(d.get("story", false))
	stash_firewood = int(d.get("stash_fw", 0))
	stash_logs = int(d.get("stash_lg", 0))
	notes_read.clear()
	for n in d.get("notes", []):
		notes_read.append(int(n))
	stage = int(d.get("stage", 0))
	if stage >= 1:
		_set_revealed(true)
		var known := false
		for e: Dictionary in game.landmarks:
			if String(e.get("name", "")) == "Shelter":
				known = true
		if not known:
			game.landmarks.append({"pos": Vector2(site.x, site.z), "col": Color(0.95, 0.75, 0.3), "name": "Shelter"})
	else:
		_mound.scale = Vector3(1.0, clampf(mound_hp / MOUND_HP, 0.25, 1.0), 1.0)
	_apply_power()
