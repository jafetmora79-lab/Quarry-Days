class_name Site
extends RefCounted
## Which ground is being worked. The engineering site is the game; the Phase 2 test area is kept as it was (--test-area, and the
## older self-tests), with its own saves.

static var engineering := true

static func half() -> float:
	return 20.0 if engineering else 10.0

static func dig_floor() -> float:
	return -11.0 if engineering else -8.0

static func start() -> Vector3:
	return Vector3(0, 0.3, 17.0) if engineering else Vector3(0, 0.3, 6.0)

static func bucket_at() -> Vector3:
	return Vector3(1.3, 0.05, 15.2) if engineering else Vector3(1.3, 0.05, 4.2)

static func yard_z() -> float:
	return 22.6 if engineering else 11.4

static func save_db() -> String:
	return "user://eng_terrain.sqlite" if engineering else "user://terrain.sqlite"

static func save_state() -> String:
	return "user://eng_state.json" if engineering else "user://state.json"
