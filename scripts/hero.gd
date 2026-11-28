extends Node3D
class_name Hero
## The main character (a Meshy rigged model, assets/people/hero.glb, slimmed by tools/slim_character.py): seen on the title screen, in the
## new-game intro, and as the first-person player's own body. It plays its walk, run, idle and talk clips, keeps animating while the world
## is paused behind the title screen, and in first person hides its head (the camera is the head) so the view is never inside it.

const MODEL := "res://assets/people/hero.glb"
const HEIGHT := 1.86                     ## his height in the world: puts his eyes at the player's eye height (FirstPerson.EYE)

var model: Node3D
var anim: AnimationPlayer
var skel: Skeleton3D
var headless := false
var _head_bones: PackedInt32Array = []
var _current := ""


static func exists() -> bool:
	return ResourceLoader.exists(MODEL)


func _init() -> void:
	name = "Hero"
	process_mode = Node.PROCESS_MODE_ALWAYS          ## animates behind the paused title screen too


func _ready() -> void:
	model = (load(MODEL) as PackedScene).instantiate() as Node3D
	add_child(model)
	# stand him on the ground at his full height, facing -Z (Godot's forward; Meshy models face +Z)
	var box := AABB()
	var first := true
	var to_model := model.global_transform.affine_inverse()
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var b := (to_model * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()     ## in the model's own space
		box = b if first else box.merge(b)
		first = false
	var k := HEIGHT / maxf(box.size.y, 0.01)
	model.scale = Vector3.ONE * k
	model.position = Vector3(0, -box.position.y * k, 0)
	model.rotation.y = PI
	skel = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for b in skel.get_bone_count():
		var n := skel.get_bone_name(b).to_lower()
		if n.ends_with("head") or n.ends_with("neck") or n.contains("headtop") or n.contains("headfront"):
			_head_bones.append(b)
	var aps := model.find_children("*", "AnimationPlayer", true, false)
	if aps.size() > 0:
		anim = aps[0] as AnimationPlayer
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL     ## advanced here, so the head can be hidden after each pose
	play("idle")


## Plays the clip whose name contains `what` ("idle", "walk", "run", "talk"); walks, runs and idles loop. Speed scales the clip.
func play(what: String, speed: float = 1.0) -> void:
	if anim == null:
		return
	anim.speed_scale = speed
	if what == _current:
		return
	for a in anim.get_animation_list():
		if String(a).to_lower().contains(what):
			var clip := anim.get_animation(a)
			clip.loop_mode = Animation.LOOP_LINEAR if what != "talk" else Animation.LOOP_NONE
			anim.play(a, 0.3)
			_current = what
			return


## First person: the head and neck (and the hat, hair and collar that follow them) shrink to nothing at the shoulders, so the camera, which is his head, never sees inside it.
## Its shadow goes with it; the body's shadow stays.
func set_headless(on: bool) -> void:
	headless = on


## Every mesh of him on these render layers (the minimap camera skips layer 2), casting shadows or not.
func set_layers(layers: int, shadows: bool = true) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = layers
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(delta: float) -> void:
	if anim != null:
		anim.advance(delta)
	if headless and skel != null:
		for b in _head_bones:
			skel.set_bone_pose_scale(b, Vector3.ONE * 0.001)
