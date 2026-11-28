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


## His right hand holds `grip` (a node on the held tool) and follows it through every swing. `from` is where his forearm comes in from,
## as a direction in the view camera's space (down and to the right, off the bottom corner of the screen): the hand sits exactly on the
## grip, the forearm runs back from it that way at its own length, and the upper arm stretches from the shoulder to the elbow to meet it.
## The shoulder and upper arm are behind and below the camera, so the stretch is never seen; what you see is his own forearm and hand on the
## handle. null lets the arm hang again.
var _grip: Node3D = null
var _grip_cam: Camera3D = null
var _from := Vector3(0.45, -1.0, 0.35)
var _arm := PackedInt32Array()                   ## upper arm, forearm, hand
var _len := Vector2.ZERO                         ## upper arm and forearm lengths (skeleton space)
var _palm := 0.0                                 ## wrist to the middle of the palm (skeleton space)
var _fingers := PackedInt32Array()               ## the hand's finger and thumb bones, curled closed round the handle
const CURL := 1.25                               ## radians each finger joint bends

## A bone by the end of its name, whatever the importer did to the rig's prefix ("mixamorig:RightHand" comes in as "mixamorig_RightHand").
func _bone_named(ending: String) -> StringName:
	for b in skel.get_bone_count():
		var n := skel.get_bone_name(b)
		if n.to_lower().ends_with(ending):
			return StringName(n)
	return &""


func hold(grip: Node3D, view: Camera3D = null, from: Vector3 = Vector3(0.45, -1.0, 0.35)) -> void:
	_grip = grip
	_grip_cam = view
	_from = from.normalized()
	if skel == null or grip == null:
		return
	_arm = PackedInt32Array([skel.find_bone(_bone_named("rightarm")), skel.find_bone(_bone_named("rightforearm")), skel.find_bone(_bone_named("righthand"))])
	var r := [skel.get_bone_global_rest(_arm[0]).origin, skel.get_bone_global_rest(_arm[1]).origin, skel.get_bone_global_rest(_arm[2]).origin]
	_len = Vector2((r[1] - r[0]).length(), (r[2] - r[1]).length())
	var knuckle := skel.find_bone(_bone_named("righthandmiddle1"))
	_palm = (skel.get_bone_global_rest(knuckle).origin - r[2]).length() * 0.6 if knuckle >= 0 else _len.y * 0.25
	_fingers.clear()
	for b in skel.get_bone_count():
		var n := skel.get_bone_name(b).to_lower()
		if n.contains("righthandmiddle") or n.contains("righthandindex") or n.contains("righthandring") or n.contains("righthandpinky"):
			_fingers.append(b)


## Turns a bone's (global, skeleton-space) pose so its length axis (+Y) points along `dir`, keeping its twist as near the animated pose as it can.
static func _aim(pose: Transform3D, dir: Vector3) -> Basis:
	var y := pose.basis.y.normalized()
	var d := dir.normalized()
	var axis := y.cross(d)
	if axis.length() < 1e-5:
		return pose.basis.orthonormalized()
	return Basis(axis.normalized(), y.signed_angle_to(d, axis.normalized())) * pose.basis.orthonormalized()


func _hold_pose() -> void:
	if _grip == null or not is_instance_valid(_grip) or _arm.size() < 3 or _arm[0] < 0 or _arm[1] < 0 or _arm[2] < 0:
		return
	var to_skel := skel.global_transform.affine_inverse()
	var handle := (to_skel.basis * _grip.global_transform.basis.y).normalized()
	var from := _from
	if _grip_cam != null:
		from = _grip_cam.global_transform.basis * _from
	var back := (to_skel.basis * from).normalized()
	back = (back - handle * back.dot(handle)).normalized()          ## the forearm comes in square to the handle, so the hand closes round it
	var hand_at := to_skel * _grip.global_position + back * _palm     ## the wrist, a palm's length back from the grip: the palm is on the handle
	var elbow := hand_at + back * _len.y
	var up_pose := skel.get_bone_global_pose(_arm[0])
	var shoulder := up_pose.origin
	# upper arm: from the shoulder to the elbow, stretched to reach it (off screen)
	var ub := _aim(up_pose, elbow - shoulder)
	var stretch := (elbow - shoulder).length() / maxf(_len.x, 0.001)
	ub = Basis(ub.x, ub.y * stretch, ub.z)
	skel.set_bone_global_pose(_arm[0], Transform3D(ub, shoulder))
	# forearm: from the elbow to the hand, its own length
	var fb := _aim(skel.get_bone_global_pose(_arm[1]), hand_at - elbow)
	skel.set_bone_global_pose(_arm[1], Transform3D(fb, elbow))
	# hand: on the grip, carrying on the forearm's line, turned so its thumb side runs up the handle
	var hb := _aim(skel.get_bone_global_pose(_arm[2]), hand_at - elbow)
	var side := handle - hb.y.normalized() * handle.dot(hb.y.normalized())
	if side.length() > 1e-4:
		var twist := hb.x.normalized().signed_angle_to(side.normalized(), hb.y.normalized())
		hb = Basis(hb.y.normalized(), twist) * hb
	skel.set_bone_global_pose(_arm[2], Transform3D(hb, hand_at))
	# fingers closed round the handle
	for f in _fingers:
		var q := skel.get_bone_pose_rotation(f)
		skel.set_bone_pose_rotation(f, q * Quaternion(Vector3.RIGHT, CURL))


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
	_hold_pose()
