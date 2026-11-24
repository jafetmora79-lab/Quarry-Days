extends RefCounted
class_name Weather
## The sky. Each day has a kind of weather, the same every time that day comes round (it is worked out from the day number, so nothing needs saving).
## Blizzards give warning: the sky darkens for 25 minutes before one hits, and the radio can tell you the day before. Never in the first three days.

const NAMES := {"clear": "Clear", "snow": "Light snow", "heavy": "Heavy snow", "wind": "Windy", "blizzard": "Blizzard"}
const WARNING_MIN := 25.0
const FADE_MIN := 20.0

static func _rng(day: int, salt: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = day * 7919 + salt * 104729 + 13
	return r

static func kind_for_day(day: int) -> String:
	var r := _rng(day, 1)
	var x := r.randf()
	if day < 3:
		return "clear" if x < 0.6 else "snow"
	var w := minf(1.0, day / 30.0)
	var p_clear := 0.45 - 0.2 * w
	var p_snow := 0.30
	var p_heavy := 0.10 + 0.05 * w
	var p_wind := 0.10
	if x < p_clear:
		return "clear"
	x -= p_clear
	if x < p_snow:
		return "snow"
	x -= p_snow
	if x < p_heavy:
		return "heavy"
	x -= p_heavy
	if x < p_wind:
		return "wind"
	return "blizzard"

## When a blizzard day's storm is at full strength: (start, end) in minutes of the day.
static func blizzard_window(day: int) -> Vector2:
	var r := _rng(day, 2)
	var start := 600.0 + r.randf() * 300.0
	return Vector2(start, start + 180.0 + r.randf() * 60.0)

## How stormy it is right now, 0..1.
static func intensity(kind: String, minute: float, day: int) -> float:
	match kind:
		"snow":
			return 0.25
		"wind":
			return 0.3
		"heavy":
			return 0.55
		"blizzard":
			var w := blizzard_window(day)
			if minute < w.x - WARNING_MIN or minute > w.y + FADE_MIN:
				return 0.1
			if minute < w.x:
				return lerpf(0.1, 1.0, (minute - (w.x - WARNING_MIN)) / WARNING_MIN)
			if minute <= w.y:
				return 1.0
			return lerpf(1.0, 0.1, (minute - w.y) / FADE_MIN)
	return 0.0

## How much colder it is outside than a plain day.
static func cold_factor(kind: String, inten: float) -> float:
	match kind:
		"snow":
			return 1.1
		"heavy":
			return 1.3
		"wind":
			return 1.4
		"blizzard":
			return 1.0 + 1.3 * maxf(0.0, (inten - 0.1) / 0.9)
	return 1.0

## True in the 25 minutes before a blizzard hits: the warning.
static func is_warning(kind: String, minute: float, day: int) -> bool:
	if kind != "blizzard":
		return false
	var w := blizzard_window(day)
	return minute >= w.x - WARNING_MIN and minute < w.x

static func in_blizzard(kind: String, minute: float, day: int) -> bool:
	if kind != "blizzard":
		return false
	var w := blizzard_window(day)
	return minute >= w.x and minute <= w.y

## What the radio says about a day: right four times in five.
static func forecast(day: int) -> String:
	var real := kind_for_day(day)
	var r := _rng(day, 3)
	if r.randf() < 0.8:
		return real
	var pool := ["clear", "snow", "heavy", "wind"] if day < 3 else ["clear", "snow", "heavy", "wind", "blizzard"]
	return pool[r.randi() % pool.size()]
