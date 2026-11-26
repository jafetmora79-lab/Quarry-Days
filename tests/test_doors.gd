extends SceneTree
## Walks a capsule from inside each kind of town building out through its door (and back in): the doorway must be clear.
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var fails := 0
	var cases := [
		["log shop", Vector2(16, 10), {"wall": "log", "h": 3.4, "shop": "diner", "porch": true}],
		["clap shop", Vector2(9, 7), {"wall": "clap", "h": 3.0, "awning": Color.RED}],
		["log home", Vector2(8, 8), {"wall": "log"}],
		["barn", Vector2(14, 10), {"wall": "barn", "h": 4.6, "door": 3.6, "chimney": false}],
		["chapel", Vector2(8, 10), {"wall": "chapel", "h": 3.4, "door": 2.2, "chimney": false, "chapel": true}],
		["tools", Vector2(12, 10), {"wall": "clap", "h": 3.4, "pumps": true, "shop": "tools"}],
	]
	var idx := 0
	for c in cases:
		var w := Node3D.new()
		root.add_child(w)
		var gnd := StaticBody3D.new()
		var gs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(200, 1, 200)
		gs.shape = bx
		gs.position.y = -0.5
		gnd.add_child(gs)
		w.add_child(gnd)
		var size: Vector2 = c[1]
		var o := Vector3(idx * 60.0, 0, 0)
		Kit.building(w, o, size, 0.0, "", Color(0.5, 0.3, 0.2), c[2])
		await physics_frame
		await physics_frame
		var p := CharacterBody3D.new()
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.35
		cap.height = 1.8
		cs.shape = cap
		cs.position.y = 0.9
		p.add_child(cs)
		w.add_child(p)
		var hz := size.y * 0.5
		p.global_position = o + Vector3(0.0, 0.15, hz - 2.0)         # inside, in line with the door
		for i in 3:
			await physics_frame
		for i in 120:
			p.velocity = Vector3(0, -2.0, 5.0)
			p.move_and_slide()
			await physics_frame
		var out_z: float = p.global_position.z - o.z
		var ok := out_z > hz + 1.5
		print("%s: from inside to z=%.2f (door at %.1f) %s" % [c[0], out_z, hz, "ok" if ok else "BLOCKED"])
		if not ok:
			fails += 1
		for i in 120:
			p.velocity = Vector3(0, -2.0, -5.0)
			p.move_and_slide()
			await physics_frame
		var back_z: float = p.global_position.z - o.z
		var ok2 := back_z < hz - 1.0
		print("%s: back inside to z=%.2f %s" % [c[0], back_z, "ok" if ok2 else "BLOCKED"])
		if not ok2:
			fails += 1
		idx += 1
	print("RESULT: doors, %d failures" % fails)
	quit(fails)
