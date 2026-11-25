extends Node
class_name GameAudio
## Everything you hear. The sounds are synthesised (tools/make_sounds.py) and live in assets/audio/. Three mixer buses: Ambient (wind, the fire), SFX (steps, the axe, animals,
## the truck) and Music. Wind follows the weather and is muffled indoors and in the truck; the furnace crackles where it stands and only while it burns; your footsteps change from
## snow to boards at the cabin door; wolves howl from the direction they are coming from; the bear's roar and huffing carry. Music is a slow generative piece that fades out in storms,
## at night and whenever a wolf pack or the bear is about. Every stream is optional: with a file missing the game just goes quiet.

const DIR := "res://assets/audio/"

var game
var wind: AudioStreamPlayer
var wind_storm: AudioStreamPlayer
var fire: AudioStreamPlayer3D
var music: AudioStreamPlayer
var engine: AudioStreamPlayer
var breath: AudioStreamPlayer
var step_player: AudioStreamPlayer
var sfx_player: AudioStreamPlayer
var howl_player: AudioStreamPlayer3D
var roar_player: AudioStreamPlayer3D
var steps_snow: Array[AudioStream] = []
var steps_wood: Array[AudioStream] = []
var steps_metal: Array[AudioStream] = []
var hatch_stream: AudioStream
var gen_start_stream: AudioStream
var chops: Array[AudioStream] = []
var howls: Array[AudioStream] = []
var fall_stream: AudioStream
var huff_stream: AudioStream
var roar_stream: AudioStream
var click_stream: AudioStream
var coin_stream: AudioStream
var rng := RandomNumberGenerator.new()
var stride := 0.0
var last_pos := Vector3.INF
var music_on := true
var sound_on := true
var bus_ambient := -1
var bus_sfx := -1
var bus_music := -1
var wind_db := -80.0                          ## what the wind is set to right now (read by the tests)
var music_db := -80.0
var howl_t := 0.0

func setup(g) -> void:
	game = g
	name = "GameAudio"
	rng.seed = 5150
	g.add_child(self)
	bus_ambient = _bus("Ambient", -3.0)
	bus_sfx = _bus("SFX", 0.0)
	bus_music = _bus("Music", -9.0)
	wind = _loop_player("wind_loop", "Ambient")
	wind_storm = _loop_player("wind_storm_loop", "Ambient")
	music = _loop_player("music_calm", "Music")
	engine = _loop_player("engine_loop", "SFX")
	breath = _loop_player("breath_cold", "SFX")
	for p in [wind, wind_storm, music, engine, breath]:
		if p != null and p.stream != null:
			p.volume_db = -80.0
			p.play()
	var fs := _load("fire_loop")
	if fs != null:
		fire = AudioStreamPlayer3D.new()
		fire.stream = _looped(fs)
		fire.bus = "Ambient"
		fire.unit_size = 4.0
		fire.max_distance = 22.0
		fire.volume_db = -80.0
		fire.position = Vector3(-2.2, 0.8, -1.7)
		g.cabin_root.add_child(fire)
		fire.play()
	step_player = AudioStreamPlayer.new()
	step_player.bus = "SFX"
	add_child(step_player)
	sfx_player = AudioStreamPlayer.new()
	sfx_player.bus = "SFX"
	add_child(sfx_player)
	howl_player = AudioStreamPlayer3D.new()
	howl_player.bus = "SFX"
	howl_player.unit_size = 80.0
	howl_player.max_distance = 1800.0
	add_child(howl_player)
	roar_player = AudioStreamPlayer3D.new()
	roar_player.bus = "SFX"
	roar_player.unit_size = 25.0
	roar_player.max_distance = 600.0
	add_child(roar_player)
	for i in 4:
		_push(steps_snow, "step_snow_%d" % i)
	for i in 2:
		_push(steps_wood, "step_wood_%d" % i)
	for i in 2:
		_push(steps_metal, "step_metal_%d" % i)
	hatch_stream = _load("hatch_open")
	gen_start_stream = _load("generator_start")
	for i in 3:
		_push(chops, "chop_%d" % i)
	for i in 2:
		_push(howls, "howl_%d" % i)
	fall_stream = _load("tree_fall")
	huff_stream = _load("bear_huff")
	roar_stream = _load("bear_roar")
	click_stream = _load("ui_click")
	coin_stream = _load("coin")

func _bus(bus_name: String, db: float) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")
	AudioServer.set_bus_volume_db(i, db)
	return i

func _load(file: String) -> AudioStream:
	var path := DIR + file + ".wav"
	if not ResourceLoader.exists(path):
		return null
	return load(path) as AudioStream

func _push(into: Array[AudioStream], file: String) -> void:
	var st := _load(file)
	if st != null:
		into.append(st)

func _looped(st: AudioStream) -> AudioStream:
	var w := (st as AudioStreamWAV).duplicate() as AudioStreamWAV
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = w.data.size() / (4 if w.stereo else 2)                    ## frames of 16-bit audio
	return w

func _loop_player(file: String, bus: String) -> AudioStreamPlayer:
	var st := _load(file)
	if st == null:
		return null
	var p := AudioStreamPlayer.new()
	p.stream = _looped(st)
	p.bus = bus
	add_child(p)
	return p

func _play_one(p: AudioStreamPlayer, st: AudioStream, db: float = 0.0, pitch: float = 1.0) -> void:
	if p == null or st == null or not sound_on:
		return
	p.stream = st
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()

# ---- events ----------------------------------------------------------------------------------------------------------------

## Footsteps: snow outside, boards in the cabin; a longer stride when sprinting, softer when you are creeping along.
func footstep(sprint: bool, indoors: bool) -> void:
	var bank := steps_wood if indoors else steps_snow
	var hollow: bool = game != null and game.bunker != null and game.bunker.on_patch(game.player.global_position)
	if hollow and not steps_metal.is_empty():
		_play_one(step_player, steps_metal[rng.randi() % steps_metal.size()], -11.0 if not sprint else -8.0, rng.randf_range(0.9, 1.1))      ## the buried hatch rings hollow underfoot
		return
	if bank.is_empty():
		return
	_play_one(step_player, bank[rng.randi() % bank.size()], -19.0 if not sprint else -14.0, rng.randf_range(0.9, 1.1))

## The shovel biting into packed snow and tossing it: a low, crunchy scrape.
func dig() -> void:
	if steps_snow.is_empty():
		return
	_play_one(sfx_player, steps_snow[rng.randi() % steps_snow.size()], -4.0, rng.randf_range(0.55, 0.7))

func chop() -> void:
	if chops.is_empty():
		return
	_play_one(sfx_player, chops[rng.randi() % chops.size()], -2.0, rng.randf_range(0.92, 1.08))

func tree_fall() -> void:
	if fall_stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = fall_stream
	p.bus = "SFX"
	p.volume_db = -3.0
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func hatch() -> void:
	_play_one(sfx_player, hatch_stream, -4.0)

func generator_start() -> void:
	_play_one(sfx_player, gen_start_stream, -4.0)

func click() -> void:
	_play_one(sfx_player, click_stream, -8.0)

func coin() -> void:
	_play_one(sfx_player, coin_stream, -5.0)

## A howl from `at` (world position), as a pack calling in the distance.
func howl(at: Vector3) -> void:
	if howls.is_empty() or not sound_on:
		return
	howl_player.global_position = at
	howl_player.stream = howls[rng.randi() % howls.size()]
	howl_player.pitch_scale = rng.randf_range(0.92, 1.08)
	howl_player.volume_db = 4.0
	howl_player.play()

func huff(at: Vector3) -> void:
	if huff_stream == null or not sound_on:
		return
	roar_player.global_position = at
	roar_player.stream = huff_stream
	roar_player.volume_db = 2.0
	roar_player.pitch_scale = rng.randf_range(0.9, 1.05)
	roar_player.play()

func roar(at: Vector3) -> void:
	if roar_stream == null or not sound_on:
		return
	roar_player.global_position = at
	roar_player.stream = roar_stream
	roar_player.volume_db = 8.0
	roar_player.pitch_scale = rng.randf_range(0.95, 1.05)
	roar_player.play()

func toggle_music() -> bool:
	music_on = not music_on
	AudioServer.set_bus_mute(bus_music, not music_on)
	return music_on

func toggle_sound() -> bool:
	sound_on = not sound_on
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), not sound_on)
	return sound_on

# ---- the mix, every frame ----------------------------------------------------------------------------------------------------

func update(delta: float) -> void:
	if game == null or game.player == null:
		return
	var g = game
	var inside: bool = g.player_indoors()
	var cab: bool = g.driving
	var muffle := 0.0
	if cab:
		muffle = 9.0
	elif inside:
		muffle = 15.0
	var storm: float = clampf(g.storm, 0.0, 1.0)
	var gust: float = 0.5 if g.weather_kind == "wind" else 0.0
	var mix := clampf(maxf(storm * 1.4, gust), 0.0, 1.0)
	# wind: always a little (the mountain is never silent), more in weather, shut out by walls
	wind_db = lerpf(-24.0, -13.0, mix) - muffle
	if wind != null:
		wind.volume_db = wind_db
	if wind_storm != null:
		wind_storm.volume_db = -80.0 if mix < 0.02 else lerpf(-34.0, -9.0, mix) - muffle
	# the fire
	if fire != null:
		fire.volume_db = -5.0 if g.s.furnace_burning() else -80.0
	# the truck's engine follows its speed
	if engine != null:
		if cab:
			engine.volume_db = -14.0 + minf(absf(g.truck.v) / 12.0, 1.0) * 5.0
			engine.pitch_scale = 0.75 + minf(absf(g.truck.v) / 14.0, 1.0) * 1.1
		else:
			engine.volume_db = -80.0
	# cold breathing and shivering grows as the warmth falls
	if breath != null:
		var sh: float = g.s.shiver()
		breath.volume_db = -80.0 if sh < 0.25 else lerpf(-26.0, -10.0, sh)
	# music: calm by day, quieter at night, gone in storms and when something dangerous is about
	if music != null:
		var d: float = g.s.daylight()
		var target := lerpf(-21.0, -13.0, d) - 30.0 * mix
		if g.predators != null and g.predators.active():
			target = -60.0
		music_db = lerpf(music_db if music_db > -79.0 else -60.0, target, clampf(delta * 0.6, 0.0, 1.0))
		music.volume_db = music_db
	# footsteps: one every stride on the ground
	var p: Vector3 = g.player.global_position
	if last_pos != Vector3.INF and not g.driving and g.player.is_on_floor():
		var moved := Vector2(p.x - last_pos.x, p.z - last_pos.z).length()
		if moved < 3.0:
			stride += moved
		var sprint := Input.is_action_pressed("sprint")
		if stride >= (2.5 if sprint else 1.9):
			stride = 0.0
			footstep(sprint, inside)
	last_pos = p

func _process(delta: float) -> void:
	update(minf(delta, 0.1))
