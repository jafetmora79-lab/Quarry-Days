extends RefCounted
class_name BearRig
## The polar bear came from Meshy rigged but not animated. Its skeleton is the same Meshy quadruped template as the wolves (every bone rests at identity rotation),
## so the wolf's hand-made clips can be retargeted bone for bone: the walk (a 1.2 s lateral-sequence cycle, diagonal legs alternating, hips and chest swaying) and the
## gallop (a 0.43 s bound, the spine flexing about 50 degrees, each leg pair moving together). The bear's front leg has a shorter chain (no upper arm, no wrist link),
## so wolf bones are mapped by their place in the limb. On top of that: a breathing idle and a hand-keyed rear-up-and-roar on the hind legs.
## The bear model faces +Z; its feet are 0.262 below its origin.

const BEAR := "res://assets/animals/polar_bear.glb"
const WOLF := "res://assets/animals/wolf_standing.glb"
const SKEL := "purebind_armature/Skeleton3D"
const FOOT_LIFT := 0.262                    ## origin to the soles, in model units

## bear bone -> [wolf bone, amplitude 0..1.5]
static func bone_map() -> Dictionary:
	var m := {
		"root": ["root", 1.0], "hips": ["hips", 1.0], "spine2": ["spine2", 1.0], "spine_03": ["spine_03", 1.0], "spine_04": ["spine_04", 1.0], "chest": ["chest", 1.0],
		"neck1": ["neck1", 0.7], "neck2": ["neck2", 0.7], "head": ["head", 0.6], "jaw_01": ["jaw_01", 1.0], "jaw": ["jaw", 1.0],
		"tail2": ["tail1", 0.7], "tail4": ["tail3", 0.7],
	}
	for side in ["L", "R"]:
		m["ear.%s_01" % side] = ["ear.%s_01" % side, 1.0]
		m["ear.%s" % side] = ["ear.%s" % side, 1.0]
		m["clavicle.%s" % side] = ["clavicle.%s" % side, 1.0]
		m["frontLwr.%s" % side] = ["frontUpr.%s" % side, 1.0]
		m["frontLeg.%s_03" % side] = ["frontLwr.%s" % side, 1.0]
		m["frontLeg.%s_04" % side] = ["frontHorselink.%s" % side, 1.0]
		m["frontFoot.%s" % side] = ["frontFoot.%s" % side, 1.0]
		m["frontToe.%s" % side] = ["frontToe.%s" % side, 1.0]
		m["rearUpr.%s" % side] = ["rearUpr.%s" % side, 1.0]
		m["rearLwr.%s" % side] = ["rearLwr.%s" % side, 1.0]
		m["rearHorselink.%s" % side] = ["rearHorselink.%s" % side, 1.0]
		m["rearLeg.%s_04" % side] = ["rearLeg.%s_05" % side, 1.0]
		m["rearFoot.%s" % side] = ["rearFoot.%s" % side, 1.0]
		m["rearToe.%s" % side] = ["rearToe.%s" % side, 1.0]
	return m

static func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skel(c)
		if r != null:
			return r
	return null

static func _find_ap(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_ap(c)
		if r != null:
			return r
	return null

## The bear with an AnimationPlayer holding: idle, walk, run, rear. Null when a file is missing. The Meshy-animated bear (its own walk and run) is preferred; the older
## unanimated model with wolf-retargeted clips is the fallback.
const BEAR_ANIM := "res://assets/animals/polar_bear_animated.glb"

static func build() -> Node3D:
	if ResourceLoader.exists(BEAR_ANIM):
		return _build_animated()
	if not ResourceLoader.exists(BEAR) or not ResourceLoader.exists(WOLF):
		return null
	var bear := (load(BEAR) as PackedScene).instantiate() as Node3D
	var wolf := (load(WOLF) as PackedScene).instantiate()
	var wap := _find_ap(wolf)
	var sk := _find_skel(bear)
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	bear.add_child(ap)
	var lib := AnimationLibrary.new()
	var walk := retarget(wap.get_animation("wolf_walk_fight_forward"), sk, 1.0, 1.0)
	_level(walk, ["hips", "spine2", "spine_03", "spine_04", "chest", "neck1", "neck2", "head", "root"], 0.0)
	_level(walk, ["clavicle.L", "clavicle.R", "frontLwr.L", "frontLwr.R", "rearUpr.L", "rearUpr.R", "rearLwr.L", "rearLwr.R"], 0.0)
	lib.add_animation("walk", walk)
	var run := retarget(wap.get_animation("wolf_run_fight_forward"), sk, 1.0, 1.0)
	_level(run, ["hips", "spine2", "spine_03", "spine_04", "chest"], 0.0, 0.55)
	_level(run, ["neck1", "neck2", "head"], 0.0, 0.25)                       ## the head rides the gallop instead of diving with the spine
	_level(run, ["clavicle.L", "clavicle.R", "frontLwr.L", "frontLwr.R", "rearUpr.L", "rearUpr.R", "rearLwr.L", "rearLwr.R"], 0.0, 0.75)
	_level(run, ["frontFoot.L", "frontFoot.R", "frontToe.L", "frontToe.R", "rearFoot.L", "rearFoot.R", "rearToe.L", "rearToe.R"], 0.0, 0.5)
	lib.add_animation("run", run)
	lib.add_animation("idle", _idle())
	lib.add_animation("rear", _rear())
	for an in ["walk", "run", "idle", "rear"]:
		_stance(lib.get_animation(an))
	for an in ["walk", "run", "idle"]:
		_ground_fit(lib.get_animation(an), sk)
	ap.add_animation_library("", lib)
	wolf.free()
	return bear

static func _loopify(src: Animation) -> Animation:
	var an := src.duplicate() as Animation
	var step := 1.0 / 30.0
	var cut := an.length - step * 0.5
	for t in an.get_track_count():
		var n := an.track_get_key_count(t)
		if n > 2 and an.track_get_key_time(t, n - 1) > cut:
			an.track_remove_key(t, n - 1)
	an.length -= step
	an.loop_mode = Animation.LOOP_LINEAR
	return an

static func _build_animated() -> Node3D:
	var bear := (load(BEAR_ANIM) as PackedScene).instantiate() as Node3D
	var ap := _find_ap(bear)
	var sk := _find_skel(bear)
	var old_lib := ap.get_animation_library("")
	var walk := _loopify(old_lib.get_animation("dog_walk"))
	var run := _loopify(old_lib.get_animation("dog_run"))
	## a library of its own: the one in the loaded scene is shared by every bear built from it
	var lib := AnimationLibrary.new()
	ap.remove_animation_library("")
	ap.add_animation_library("", lib)
	lib.add_animation("walk", walk)
	lib.add_animation("run", run)
	var idle := _idle_from(walk, sk)
	var rear := _rear()
	lib.add_animation("idle", idle)
	lib.add_animation("rear", rear)
	_flatten_paws(walk, sk)
	_flatten_paws(run, sk)
	_flatten_paws(idle, sk)
	_flatten_paws(rear, sk)
	return bear

## Standing still on the new rig: the walk frame where all four legs are closest together, held, with the breathing of _idle() laid over the ribs, neck and head.
static func _idle_from(walk: Animation, sk: Skeleton3D) -> Animation:
	var feet: Array = []
	for n in ["frontFoot.L", "frontFoot.R", "rearFoot.L", "rearFoot.R"]:
		feet.append(sk.find_bone(n))
	var best_t := 0.0
	var best := 1e9
	for k in 30:
		var tm := walk.length * float(k) / 30.0
		sk.reset_bone_poses()
		for t in walk.get_track_count():
			var b := sk.find_bone(str(walk.track_get_path(t)).get_slice(":", 1))
			if b < 0:
				continue
			if walk.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(b, walk.rotation_track_interpolate(t, tm))
			elif walk.track_get_type(t) == Animation.TYPE_POSITION_3D:
				sk.set_bone_pose_position(b, walk.position_track_interpolate(t, tm))
		sk.force_update_all_bone_transforms()
		var spread := absf(sk.get_bone_global_pose(feet[0]).origin.z - sk.get_bone_global_pose(feet[1]).origin.z) + absf(sk.get_bone_global_pose(feet[2]).origin.z - sk.get_bone_global_pose(feet[3]).origin.z)
		if spread < best:
			best = spread
			best_t = tm
	var an := Animation.new()
	an.length = 4.0
	an.loop_mode = Animation.LOOP_LINEAR
	var breath := _idle()
	for t in walk.get_track_count():
		var type := walk.track_get_type(t)
		if type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_POSITION_3D:
			continue
		var path := walk.track_get_path(t)
		var bone := str(path).get_slice(":", 1)
		var ti := an.add_track(type)
		an.track_set_path(ti, path)
		an.track_set_interpolation_type(ti, Animation.INTERPOLATION_LINEAR)
		if type == Animation.TYPE_POSITION_3D:
			var pv: Vector3 = walk.position_track_interpolate(t, best_t)
			an.position_track_insert_key(ti, 0.0, pv)
			an.position_track_insert_key(ti, an.length, pv)
			continue
		var base: Quaternion = walk.rotation_track_interpolate(t, best_t)
		var bt := breath.find_track(path, Animation.TYPE_ROTATION_3D)
		for k in 9:
			var tm := an.length * float(k) / 8.0
			var q := base
			if bt >= 0:
				q = base * breath.rotation_track_interpolate(bt, tm)
			an.rotation_track_insert_key(ti, tm, q)
	return an

static func _flatten_paws(an: Animation, sk: Skeleton3D) -> void:
	_flat_paw_fit(an, sk)

## A wolf clip put onto the bear: bone by bone through bone_map(), rotations scaled by the per-bone amplitude times `amp` (1.0 as the wolf moves), the root's up-and-down
## and forward drift scaled by `drift`. The wolf's clips repeat on their first frame, so the duplicate last key is dropped and the clip loops without a hitch.
static func retarget(src: Animation, sk: Skeleton3D, amp: float, drift: float) -> Animation:
	var out := Animation.new()
	var map := bone_map()
	out.length = src.length
	out.loop_mode = Animation.LOOP_LINEAR
	for t in src.get_track_count():
		var path := str(src.track_get_path(t))
		var wbone := path.get_slice(":", 1)
		var bbone := ""
		var a := 1.0
		for k in map:
			if String(map[k][0]) == wbone:
				bbone = k
				a = float(map[k][1])
				break
		if bbone == "":
			continue
		var type := src.track_get_type(t)
		if type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_POSITION_3D:
			continue
		var ti := out.add_track(type)
		out.track_set_path(ti, NodePath("%s:%s" % [SKEL, bbone]))
		out.track_set_interpolation_type(ti, Animation.INTERPOLATION_LINEAR)
		var keys := src.track_get_key_count(t)
		var first = src.track_get_key_value(t, 0)
		var last = src.track_get_key_value(t, keys - 1)
		var count := keys
		if keys > 2 and absf(src.track_get_key_time(t, keys - 1) - src.length) < 0.001:
			count = keys - 1
		elif type == Animation.TYPE_ROTATION_3D and (first as Quaternion).is_equal_approx(last) and keys > 2:
			count = keys - 1
		for k in count:
			var tm := src.track_get_key_time(t, k)
			var v = src.track_get_key_value(t, k)
			if type == Animation.TYPE_ROTATION_3D:
				out.rotation_track_insert_key(ti, tm, Quaternion.IDENTITY.slerp(v as Quaternion, clampf(a * amp, 0.0, 1.6)))
			else:
				var p: Vector3 = v
				var p0: Vector3 = first
				var rest := sk.get_bone_rest(sk.find_bone(bbone)).origin      ## the bear's own place for this bone; only the wolf's motion is added
				out.position_track_insert_key(ti, tm, rest + (p - p0) * drift)
	return out

## Keeps the rhythm but straightens the posture: the wolf walks crouched (shoulders low, nose down); the bear should carry its body level with a low head.
## The average pose of the listed bones is removed from the clip (all of it for the spine, `keep` of it for the head and neck), leaving only the swaying.
static func _level(an: Animation, bones: Array, keep: float, swing: float = 1.0) -> Animation:
	for t in an.get_track_count():
		if an.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := str(an.track_get_path(t)).get_slice(":", 1)
		if not bones.has(bone):
			continue
		var n := an.track_get_key_count(t)
		var sum := Vector4.ZERO
		var ref: Quaternion = an.track_get_key_value(t, 0)
		for k in n:
			var q: Quaternion = an.track_get_key_value(t, k)
			if q.dot(ref) < 0.0:
				q = -q
			sum += Vector4(q.x, q.y, q.z, q.w)
		var mean := Quaternion(sum.x, sum.y, sum.z, sum.w).normalized()
		var frac := keep
		var rem := Quaternion.IDENTITY.slerp(mean, 1.0 - frac).inverse()
		for k in n:
			var q: Quaternion = an.track_get_key_value(t, k)
			an.track_set_key_value(t, k, Quaternion.IDENTITY.slerp((rem * q).normalized(), swing))
	return an

## The model's bind pose is a seated bear (hind legs folded, front paws dangling). This pose, applied under every clip, puts it on four straight legs with the back level.
const STANCE := {
	"hips": Vector3(14, 0, 0),
}

static func _stance(an: Animation) -> void:
	for bone in STANCE:
		var e: Vector3 = STANCE[bone]
		var sq := _q(e.x, e.y, e.z)
		var path := NodePath("%s:%s" % [SKEL, bone])
		var t := an.find_track(path, Animation.TYPE_ROTATION_3D)
		if t < 0:
			t = an.add_track(Animation.TYPE_ROTATION_3D)
			an.track_set_path(t, path)
			an.rotation_track_insert_key(t, 0.0, Quaternion.IDENTITY)
			an.rotation_track_insert_key(t, an.length, Quaternion.IDENTITY)
		for k in an.track_get_key_count(t):
			var q: Quaternion = an.track_get_key_value(t, k)
			an.track_set_key_value(t, k, sq * q)

## Keeps the paws on the ground. The vertices that belong to the paws are skinned on the CPU for each frame of the clip (30 per second); the root is then raised or
## lowered so the lowest paw vertex sits exactly on the ground (y = -FOOT_LIFT in model space): never below it, and one paw always planted.
static func _foot_vertices(sk: Skeleton3D) -> Array:
	var feet := {}                            ## bone -> the paw (foot) bone it belongs to
	for n in ["frontFoot.L", "frontFoot.R", "rearFoot.L", "rearFoot.R"]:
		var i := sk.find_bone(n)
		if i >= 0:
			feet[i] = i
			var ti := sk.find_bone(n.replace("Foot", "Toe"))
			if ti >= 0:
				feet[ti] = i
	var out := []
	for c in sk.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null or mi.skin == null:
			continue
		var skin := mi.skin
		var slot_bone := PackedInt32Array()
		var slot_bind: Array[Transform3D] = []
		for k in skin.get_bind_count():
			var bi := skin.get_bind_bone(k)
			if bi < 0:
				bi = sk.find_bone(skin.get_bind_name(k))
			slot_bone.append(bi)
			slot_bind.append(skin.get_bind_pose(k))
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			if bones.is_empty():
				continue
			var per := bones.size() / verts.size()
			for v in verts.size():
				var foot_w := 0.0
				var paw := -1
				for k in per:
					if feet.has(slot_bone[bones[v * per + k]]):
						foot_w += wts[v * per + k]
						paw = int(feet[slot_bone[bones[v * per + k]]])
				if foot_w > 0.5:
					var infl := []
					for k in per:
						if wts[v * per + k] > 0.0:
							infl.append([slot_bone[bones[v * per + k]], slot_bind[bones[v * per + k]], wts[v * per + k]])
					out.append([mi.transform * verts[v], infl, paw])
	return out

## A bear walks on the whole sole, not on its toes like the dog the clips were made for. For every frame the paws are solved on the CPU: each paw is turned about the
## side-to-side axis until its own vertices are as flat as they can be (the full sole on the floor), and while the leg is in the air it hangs a little toe-down.
## Then the root is raised or lowered so the lowest paw vertex sits exactly on the ground.
static func _skin(sk: Skeleton3D, item: Array) -> Vector3:
	var p := Vector3.ZERO
	for inf in item[1]:
		p += float(inf[2]) * ((sk.get_bone_global_pose(int(inf[0])) * (inf[1] as Transform3D)) * (item[0] as Vector3))
	return p

static func _pose_at(sk: Skeleton3D, an: Animation, clip_rot: Dictionary, root: int, root_track: int, tm: float, skip: Array) -> void:
	sk.reset_bone_poses()
	for b in clip_rot:
		if not skip.has(b):
			sk.set_bone_pose_rotation(b, an.rotation_track_interpolate(clip_rot[b], tm))
	if root_track >= 0:
		sk.set_bone_pose_position(root, an.position_track_interpolate(root_track, tm))

static func _flat_paw_fit(an: Animation, sk: Skeleton3D) -> void:
	var fv := _foot_vertices(sk)
	var root := sk.find_bone("root")
	if fv.is_empty() or root < 0:
		return
	var paw_names := ["frontFoot.L", "frontFoot.R", "rearFoot.L", "rearFoot.R"]
	var root_track := an.find_track(NodePath("%s:root" % SKEL), Animation.TYPE_POSITION_3D)
	var clip_rot := {}
	var paws: Array = []
	for nm in paw_names:
		paws.append(sk.find_bone(nm))
	for t in an.get_track_count():
		var bone := sk.find_bone(str(an.track_get_path(t)).get_slice(":", 1))
		if bone >= 0 and an.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			clip_rot[bone] = t
	var steps := maxi(2, int(round(an.length * 30.0)))
	var low_y := {}
	for p in paws:
		low_y[p] = []
	# pass 1: where each paw is with the clip's own rotations
	for k in steps:
		_pose_at(sk, an, clip_rot, root, root_track, an.length * float(k) / float(steps), [])
		sk.force_update_all_bone_transforms()
		var lows := {}
		for p in paws:
			lows[p] = 1e9
		for item in fv:
			lows[item[2]] = minf(lows[item[2]], _skin(sk, item).y)
		for p in paws:
			low_y[p].append(lows[p])
	var floor_y := {}
	for p in paws:
		var m := 1e9
		for v in low_y[p]:
			m = minf(m, v)
		floor_y[p] = m
	# pass 2: flatten, with the paw hanging a little while it is lifted
	var rot_keys := {}
	for p in paws:
		rot_keys[p] = []
	var lows_all := []
	for k in steps:
		_pose_at(sk, an, clip_rot, root, root_track, an.length * float(k) / float(steps), [])
		sk.force_update_all_bone_transforms()
		for p in paws:
			var pts: Array = []
			for item in fv:
				if int(item[2]) == p:
					pts.append(_skin(sk, item))
			var o := sk.get_bone_global_pose(p).origin
			var best := 0.0
			var best_n := -1
			for ai in 49:
				var th := deg_to_rad(-60.0 + 2.5 * float(ai))
				var rb := Basis(Vector3.RIGHT, th)
				var ys: Array = []
				var lo := 1e9
				for q in pts:
					var y: float = (o + rb * ((q as Vector3) - o)).y
					ys.append(y)
					lo = minf(lo, y)
				var n := 0                      ## how many paw vertices lie on the lowest plane: the flatter the sole, the more
				for y in ys:
					if float(y) < lo + 0.012:
						n += 1
				if n > best_n or (n == best_n and absf(th) < absf(best)):
					best_n = n
					best = th
			var lift := clampf((float(low_y[p][k]) - float(floor_y[p])) / 0.07, 0.0, 1.0)
			var rw := Basis(Vector3.RIGHT, best + deg_to_rad(26.0) * lift)
			var par := sk.get_bone_parent(p)
			var target := rw * sk.get_bone_global_pose(p).basis
			var pg := sk.get_bone_global_pose(par).basis * sk.get_bone_rest(p).basis
			var local := (pg.inverse() * target).get_rotation_quaternion()
			rot_keys[p].append(local)
			sk.set_bone_pose_rotation(p, local)
			var tb := sk.find_bone(sk.get_bone_name(p).replace("Foot", "Toe"))
			if tb >= 0:
				sk.set_bone_pose_rotation(tb, Quaternion.IDENTITY)
		sk.force_update_all_bone_transforms()
		var low := 1e9
		for item in fv:
			low = minf(low, _skin(sk, item).y)
		lows_all.append(low)
	# write the tracks: paws, toes, and the root raised or lowered to the ground
	var oldpos := []
	if root_track >= 0:
		for k in steps:
			oldpos.append(an.position_track_interpolate(root_track, an.length * float(k) / float(steps)))
	else:
		for k in steps:
			oldpos.append(sk.get_bone_rest(root).origin)
	for p in paws:
		var nm := sk.get_bone_name(p)
		for bn in [nm, nm.replace("Foot", "Toe")]:
			var tr := an.find_track(NodePath("%s:%s" % [SKEL, bn]), Animation.TYPE_ROTATION_3D)
			if tr >= 0:
				an.remove_track(tr)
	var rp := an.find_track(NodePath("%s:root" % SKEL), Animation.TYPE_POSITION_3D)
	if rp >= 0:
		an.remove_track(rp)
	var rt := an.add_track(Animation.TYPE_POSITION_3D)
	an.track_set_path(rt, NodePath("%s:root" % SKEL))
	an.track_set_interpolation_type(rt, Animation.INTERPOLATION_LINEAR)
	for k in steps:
		an.position_track_insert_key(rt, an.length * float(k) / float(steps), (oldpos[k] as Vector3) + Vector3(0, -FOOT_LIFT - float(lows_all[k]), 0))
	for p in paws:
		var nm := sk.get_bone_name(p)
		var tf := an.add_track(Animation.TYPE_ROTATION_3D)
		an.track_set_path(tf, NodePath("%s:%s" % [SKEL, nm]))
		var tt := an.add_track(Animation.TYPE_ROTATION_3D)
		an.track_set_path(tt, NodePath("%s:%s" % [SKEL, nm.replace("Foot", "Toe")]))
		for k in steps:
			var tm := an.length * float(k) / float(steps)
			an.rotation_track_insert_key(tf, tm, rot_keys[p][k])
			an.rotation_track_insert_key(tt, tm, Quaternion.IDENTITY)
	sk.reset_bone_poses()
	sk.force_update_all_bone_transforms()

static func _ground_fit(an: Animation, sk: Skeleton3D) -> void:
	var fv := _foot_vertices(sk)
	var root := sk.find_bone("root")
	if fv.is_empty() or root < 0:
		return
	var old := an.find_track(NodePath("%s:root" % SKEL), Animation.TYPE_POSITION_3D)
	if old >= 0:
		an.remove_track(old)                  ## removed first, so the other track indices stay valid
	## the paws are driven from here: flat on the ground when planted, hanging a little toe-down while the leg is in the air (never cocked up)
	var paw_names := ["frontFoot.L", "frontFoot.R", "rearFoot.L", "rearFoot.R"]
	var toe_names := ["frontToe.L", "frontToe.R", "rearToe.L", "rearToe.R"]
	for nm in paw_names + toe_names:
		var tr := an.find_track(NodePath("%s:%s" % [SKEL, nm]), Animation.TYPE_ROTATION_3D)
		if tr >= 0:
			an.remove_track(tr)
	var rot_tracks: Dictionary = {}
	for t in an.get_track_count():
		var bone := sk.find_bone(str(an.track_get_path(t)).get_slice(":", 1))
		if bone >= 0 and an.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			rot_tracks[bone] = t
	sk.reset_bone_poses()
	for b in rot_tracks:
		if str(sk.get_bone_name(b)) == "hips":
			sk.set_bone_pose_rotation(b, an.rotation_track_interpolate(rot_tracks[b], 0.0))
	sk.force_update_all_bone_transforms()
	var paws := {}
	for nm in paw_names:
		var bi := sk.find_bone(nm)
		var g := sk.get_bone_global_pose(bi)
		paws[bi] = [g.basis.orthonormalized(), g.origin.y, an.add_track(Animation.TYPE_ROTATION_3D), sk.find_bone(toe_names[paw_names.find(nm)]), an.add_track(Animation.TYPE_ROTATION_3D)]
		an.track_set_path(paws[bi][2], NodePath("%s:%s" % [SKEL, nm]))
		an.track_set_path(paws[bi][4], NodePath("%s:%s" % [SKEL, toe_names[paw_names.find(nm)]]))
	var rt := an.add_track(Animation.TYPE_POSITION_3D)
	an.track_set_path(rt, NodePath("%s:root" % SKEL))
	an.track_set_interpolation_type(rt, Animation.INTERPOLATION_LINEAR)
	var rest_pos := sk.get_bone_rest(root).origin
	var steps := maxi(2, int(round(an.length * 30.0)))
	for k in steps + 1:
		var tm := an.length * float(k) / float(steps)
		sk.reset_bone_poses()
		for b in rot_tracks:
			sk.set_bone_pose_rotation(b, an.rotation_track_interpolate(rot_tracks[b], tm))
		sk.force_update_all_bone_transforms()
		for bi in paws:
			var pw: Array = paws[bi]
			var lift := clampf((sk.get_bone_global_pose(bi).origin.y - float(pw[1])) / 0.08, 0.0, 1.0)
			var target: Basis = Basis(Vector3.RIGHT, deg_to_rad(28.0) * lift) * (pw[0] as Basis)
			var par := sk.get_bone_parent(bi)
			var pg := sk.get_bone_global_pose(par).basis * sk.get_bone_rest(bi).basis
			var local := (pg.inverse() * target).get_rotation_quaternion()
			sk.set_bone_pose_rotation(bi, local)
			sk.set_bone_pose_rotation(int(pw[3]), Quaternion.IDENTITY)
			an.rotation_track_insert_key(pw[2], tm, local)
			an.rotation_track_insert_key(pw[4], tm, Quaternion.IDENTITY)
			sk.force_update_all_bone_transforms()
		var low := 1e9
		for item in fv:
			var p := Vector3.ZERO
			for inf in item[1]:
				p += float(inf[2]) * ((sk.get_bone_global_pose(int(inf[0])) * (inf[1] as Transform3D)) * (item[0] as Vector3))
			low = minf(low, p.y)
		an.position_track_insert_key(rt, tm, rest_pos + Vector3(0, -FOOT_LIFT - low, 0))
	sk.reset_bone_poses()

static func _q(x_deg: float, y_deg: float = 0.0, z_deg: float = 0.0) -> Quaternion:
	return Quaternion.from_euler(Vector3(deg_to_rad(x_deg), deg_to_rad(y_deg), deg_to_rad(z_deg)))

static func _track(a: Animation, bone: String) -> int:
	var ti := a.add_track(Animation.TYPE_ROTATION_3D)
	a.track_set_path(ti, NodePath("%s:%s" % [SKEL, bone]))
	a.track_set_interpolation_type(ti, Animation.INTERPOLATION_CUBIC)
	return ti

## Standing still: slow breathing in the ribs, the head swaying, an ear flick.
static func _idle() -> Animation:
	var a := Animation.new()
	a.length = 4.0
	a.loop_mode = Animation.LOOP_LINEAR
	var specs := {
		"chest": [Vector3(1.6, 0, 0), 1.0], "spine_04": [Vector3(0.8, 0, 0), 1.0],
		"neck1": [Vector3(2.0, 5.0, 0), 1.0], "neck2": [Vector3(1.5, 4.0, 0), 1.0], "head": [Vector3(-2.0, 8.0, 0), 1.0],
		"tail2": [Vector3(0, 6.0, 0), 1.0], "ear.L": [Vector3(0, 0, 8.0), 1.0], "ear.R": [Vector3(0, 0, -6.0), 1.0],
	}
	for bone in specs:
		var amp: Vector3 = specs[bone][0]
		var ti := _track(a, bone)
		for k in 5:
			var ph := float(k) / 4.0 * TAU
			a.rotation_track_insert_key(ti, a.length * float(k) / 4.0, _q(amp.x * sin(ph), amp.y * sin(ph + 0.8), amp.z * maxf(0.0, sin(ph * 2.0 + 0.5))))
	return a

## Up on the hind legs to scare: rises (0.9 s), holds with the front paws out and the mouth open, roaring and swaying (2.4 s), then drops back (0.8 s).
## The hips swing the whole body up about their X axis; the thighs swing back the same amount so the hind legs stay planted exactly as they were.
static func _rear() -> Animation:
	var a := Animation.new()
	a.length = 4.1
	a.loop_mode = Animation.LOOP_NONE
	var up := 0.9
	var hold_end := 3.3
	var rise_k := [0.0, 0.25, 0.55, up]
	# [bone, pose at full height (x, y, z degrees)]
	var pose := {
		"hips": Vector3(-58, 0, 0),
		"rearUpr.L": Vector3(58, 0, 0), "rearUpr.R": Vector3(58, 0, 0),
		"spine2": Vector3(-8, 0, 0), "spine_03": Vector3(-6, 0, 0), "spine_04": Vector3(-4, 0, 0), "chest": Vector3(-3, 0, 0),
		"neck1": Vector3(24, 0, 0), "neck2": Vector3(20, 0, 0), "head": Vector3(14, 0, 0),
		"clavicle.L": Vector3(26, 0, -8), "clavicle.R": Vector3(26, 0, 8),
		"frontLwr.L": Vector3(34, 0, -10), "frontLwr.R": Vector3(34, 0, 10),
		"frontLeg.L_03": Vector3(30, 0, 0), "frontLeg.R_03": Vector3(30, 0, 0),
		"frontFoot.L": Vector3(-12, 0, 0), "frontFoot.R": Vector3(-12, 0, 0),
		"tail2": Vector3(20, 0, 0),
	}
	for bone in pose:
		var p: Vector3 = pose[bone]
		var ti := _track(a, bone)
		a.rotation_track_insert_key(ti, 0.0, Quaternion.IDENTITY)
		for k in rise_k:
			if k == 0.0:
				continue
			var f := smoothstep(0.0, up, k)
			a.rotation_track_insert_key(ti, k, _q(p.x * f, p.y * f, p.z * f))
		# the hold: a slow sway of the body and a head that swings as it roars
		var sway := 0.0
		var steps := 8
		for i in range(1, steps + 1):
			var tm := up + (hold_end - up) * float(i) / float(steps)
			var ph := float(i) / float(steps) * TAU
			var extra := Vector3.ZERO
			if bone == "hips":
				extra = Vector3(2.0 * sin(ph * 0.5), 3.0 * sin(ph), 0)
			elif bone == "head":
				extra = Vector3(-8.0 * maxf(0.0, sin(ph * 2.0)), 10.0 * sin(ph * 2.0 + 1.0), 0)
			elif bone.begins_with("clavicle") or bone.begins_with("frontLwr"):
				extra = Vector3(5.0 * sin(ph * 2.0), 0, 0)
			a.rotation_track_insert_key(ti, tm, _q(p.x + extra.x, p.y + extra.y, p.z + extra.z))
		# and back down
		a.rotation_track_insert_key(ti, hold_end + 0.45, _q(p.x * 0.35, p.y * 0.35, p.z * 0.35))
		a.rotation_track_insert_key(ti, a.length, Quaternion.IDENTITY)
	# the mouth opens for the roar
	var jt := _track(a, "jaw_01")
	a.rotation_track_insert_key(jt, 0.0, Quaternion.IDENTITY)
	a.rotation_track_insert_key(jt, 1.0, Quaternion.IDENTITY)
	a.rotation_track_insert_key(jt, 1.25, _q(34))
	a.rotation_track_insert_key(jt, 1.6, _q(26))
	a.rotation_track_insert_key(jt, 1.9, _q(36))
	a.rotation_track_insert_key(jt, 2.3, _q(28))
	a.rotation_track_insert_key(jt, 2.7, _q(36))
	a.rotation_track_insert_key(jt, 3.1, _q(4))
	a.rotation_track_insert_key(jt, a.length, Quaternion.IDENTITY)
	return a
