class_name Station
extends Node3D
## The selling yard, just outside the diggable square: the Cash Hopper model from the original game and four upgrade boards.
## It only SHOWS what Economy has booked (the rule the original hopper followed).

static var HOPPER_AT := Vector3(3.2, 0.0, 11.4)
const HOPPER_SCALE := 0.65
static var POSTS_AT := Vector3(-3.4, 0.0, 11.2)
const PALETTE := {
	"HopSteel": Color(0.31, 0.39, 0.34), "HopSteelDk": Color(0.20, 0.26, 0.23), "HopRust": Color(0.49, 0.27, 0.13),
	"HopRustDk": Color(0.33, 0.18, 0.09), "HopYellow": Color(0.90, 0.69, 0.13), "HopIron": Color(0.15, 0.15, 0.16),
	"HopBrass": Color(0.80, 0.61, 0.24), "HopConcrete": Color(0.50, 0.50, 0.47), "HopStain": Color(0.22, 0.20, 0.17),
	"HopScreen": Color(0.10, 0.18, 0.12), "HopScreenG": Color(0.25, 0.7, 0.35), "HopBill": Color(0.45, 0.70, 0.42),
	"HopCoin": Color(0.95, 0.8, 0.3), "HopRock": Color(0.70, 0.68, 0.62), "HopGlow": Color(1.0, 0.8, 0.4),
	"HopAmber": Color(1.0, 0.65, 0.15), "HopGearGlow": Color(0.9, 0.75, 0.35),
}

var model: Node3D
var anim: AnimationPlayer
var pile: Pile
var screen: Label3D
var popup: Label3D
var posts := {}            ## upgrade key -> {"at": Vector3, "label": Label3D}
var _popup_time := 0.0
var _drawer_time := 0.0
var _cash: Array[Node3D] = []

func _ready() -> void:
	HOPPER_AT.z = Site.yard_z()
	POSTS_AT.z = Site.yard_z() - 0.2
	_block(Vector3(12.0, 0.04, 2.8), Vector3(-0.2, 0.0, Site.yard_z()), Color(0.6, 0.6, 0.58), false)
	model = (load("res://assets/WLD_QD_cash_hopper.glb") as PackedScene).instantiate()
	model.scale = Vector3.ONE * HOPPER_SCALE
	model.position = HOPPER_AT
	add_child(model)
	_paint(model)
	anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var rocks := model.find_child("Fill", true, false) as Node3D
	if rocks:
		rocks.visible = false
	for i in 4:
		var c := model.find_child("Cash_%d" % (i + 1), true, false) as Node3D
		if c:
			c.visible = false
			_cash.append(c)
	_solid(Vector3(1.3, 1.4, 1.3), HOPPER_AT + Vector3(0, 0.7, 0))
	pile = Pile.new(0.85, 0.28)
	pile.position = Vector3(0, 1.62, 0)
	model.add_child(pile)
	screen = _text(HOPPER_AT + Vector3(0, 2.0, 0), 56)
	popup = _text(HOPPER_AT + Vector3(0, 2.35, 0), 110)
	popup.modulate = Color(0.45, 1.0, 0.45)
	var i := 0
	for key in Economy.UPGRADES:
		var at := POSTS_AT + Vector3(i * 1.25 - 1.875, 0, 0)
		_block(Vector3(0.14, 1.0, 0.14), at + Vector3(0, 0.5, 0), Color(0.42, 0.3, 0.18), true)
		_block(Vector3(1.1, 0.62, 0.06), at + Vector3(0, 1.3, 0.01), Color(0.13, 0.16, 0.2), true)
		posts[key] = {"at": at + Vector3(0, 1.3, 0), "label": _text(at + Vector3(0, 1.3, -0.04), 30, false)}
		i += 1
	_text(POSTS_AT + Vector3(0, 2.0, 0), 64).text = "UPGRADES"

## The model carries only material names; the colours are the original game's palette (scripts/art/world_models.gd).
func _paint(n: Node) -> void:
	if n is MeshInstance3D:
		for i in n.mesh.get_surface_count():
			var mat: Material = n.mesh.surface_get_material(i)
			if mat is BaseMaterial3D and PALETTE.has(mat.resource_name):
				mat.albedo_color = PALETTE[mat.resource_name]
	for c in n.get_children():
		_paint(c)

func _block(size: Vector3, at: Vector3, color: Color, solid: bool) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	m.material_override = mat
	m.position = at
	add_child(m)
	if solid:
		_solid(size, at)

## Layer 4: the player bumps into it; the digging ray passes by.
func _solid(size: Vector3, at: Vector3) -> void:
	var s := StaticBody3D.new()
	s.collision_layer = 8
	s.collision_mask = 0
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	s.add_child(c)
	s.position = at
	add_child(s)

func _text(at: Vector3, size: int, billboard := true) -> Label3D:
	var l := Label3D.new()
	l.position = at
	l.font_size = size
	l.outline_size = 14
	l.pixel_size = 0.0035
	if billboard:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	else:
		l.rotation.y = PI      # faces the quarry (-Z)
	add_child(l)
	return l

func mouth() -> Vector3:
	return HOPPER_AT + Vector3(0, 2.1 * HOPPER_SCALE, 0)

func sale(dollars: float) -> void:
	popup.text = "+$%.0f" % dollars
	_popup_time = 1.6
	_drawer_time = 1.4
	_play("DrawerOpen")
	for c in _cash:
		c.visible = true

func _play(clip: String) -> void:
	if anim and anim.has_animation(clip) and anim.current_animation != clip:
		anim.play(clip)

func refresh(eco: Economy, pending: float, delta: float) -> void:
	pile.show_mix(eco.hopper)
	var f := eco.hopper.fraction()
	pile.scale = Vector3(lerpf(0.55, 1.0, f), 0.3 + f, lerpf(0.55, 1.0, f))
	pile.position.y = lerpf(1.55, 1.95, f)
	screen.text = "SELLING  $%.0f\n%d / %d L" % [pending, roundi(eco.hopper.total() * 1000.0), roundi(eco.hopper.capacity * 1000.0)] \
		if eco.hopper.total() > 0.001 else "CASH HOPPER"
	_popup_time -= delta
	_drawer_time -= delta
	popup.visible = _popup_time > 0.0
	popup.position.y = HOPPER_AT.y + 2.35 + (1.6 - maxf(_popup_time, 0.0)) * 0.25
	if _drawer_time <= 0.0:
		for c in _cash:
			c.visible = false
		if eco.hopper.total() > 0.001:
			if anim and not anim.is_playing():
				anim.play("Processing")
			else:
				_play("Processing")
		else:
			_play("Idle")
	for key in posts:
		var d: Dictionary = Economy.UPGRADES[key]
		var cost := eco.cost(key)
		var text: String = "%s  Lv %d\n%s" % [d["name"], eco.levels[key] + 1, _fmt(d["unit"], eco.value(key))]
		if cost >= 0:
			text += " > %s\n$%d" % [_fmt(d["unit"], d["values"][eco.levels[key] + 1]), cost]
		else:
			text += "\nMAX"
		var l: Label3D = posts[key]["label"]
		l.text = text
		l.modulate = Color(0.55, 1.0, 0.55) if cost >= 0 and eco.money >= cost else Color.WHITE

func _fmt(unit: String, v: float) -> String:
	return "x%.1f" % v if unit == "x" else "%d %s" % [roundi(v * 1000.0), unit]
