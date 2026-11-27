extends RefCounted
class_name Settings
## The player's settings, kept in user://settings.cfg between runs: volumes, mouse sensitivity, field of view, fullscreen and the warm filter.
## Static, so the player, the menus and the audio read the same values. `apply(game)` pushes them into the running game.

const PATH := "user://settings.cfg"

static var master := 1.0
static var music := 0.8
static var effects := 1.0
static var mouse_sens := 1.0             ## 1 = the game's default turn speed
static var fov := 75.0
static var fullscreen := false
static var warm_filter := true
static var show_compass := true
static var _loaded := false

static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	master = float(cf.get_value("audio", "master", master))
	music = float(cf.get_value("audio", "music", music))
	effects = float(cf.get_value("audio", "effects", effects))
	mouse_sens = float(cf.get_value("controls", "mouse_sens", mouse_sens))
	fov = float(cf.get_value("video", "fov", fov))
	fullscreen = bool(cf.get_value("video", "fullscreen", fullscreen))
	warm_filter = bool(cf.get_value("video", "warm_filter", warm_filter))
	show_compass = bool(cf.get_value("video", "show_compass", show_compass))

static func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "master", master)
	cf.set_value("audio", "music", music)
	cf.set_value("audio", "effects", effects)
	cf.set_value("controls", "mouse_sens", mouse_sens)
	cf.set_value("video", "fov", fov)
	cf.set_value("video", "fullscreen", fullscreen)
	cf.set_value("video", "warm_filter", warm_filter)
	cf.set_value("video", "show_compass", show_compass)
	cf.save(PATH)

## Volume as an offset on top of each bus's own mix level.
static func _db(v: float) -> float:
	return -80.0 if v <= 0.001 else linear_to_db(v)

static func apply(game: Node) -> void:
	var buses := {"Master": [master, 0.0], "Music": [music, -9.0], "SFX": [effects, 0.0], "Ambient": [effects, -3.0]}
	for bus: String in buses:
		var i := AudioServer.get_bus_index(bus)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, float(buses[bus][1]) + _db(float(buses[bus][0])))
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.get_name() != "headless" and DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)
	if game != null:
		var wf = game.get("warm_filter")
		if wf != null:
			wf.enabled = warm_filter
