extends RefCounted
class_name Survival
## The numbers behind the game: time of day, warmth, hunger, stamina and the furnace's fuel. No nodes in here, so tests can drive it directly.
## All rates are per game minute; one real second is one game minute (a 24-minute day).

const DAY_MIN := 1440.0
const SUNRISE := 420.0                 ## 07:00
const SUNSET := 1080.0                 ## 18:00 (early winter; the days shorten later)

var minutes: float = 480.0             ## the clock, from the start of day 0
var warmth: float = 100.0
var hunger: float = 60.0               ## 100 is full
var stamina: float = 100.0
var fuel: float = 0.0                  ## furnace burn time left, game minutes
var fuel_max: float = 480.0            ## a bigger furnace holds more
var fuel_rate: float = 1.0             ## 1.0 is the bare cabin; sealing and insulating lower it
var warm_mult: float = 1.0             ## windows make the room warm you faster
var sleep_buff: float = 0.0            ## a bedroom: you wake rested
var buff: float = 0.0                  ## minutes left of a good breakfast: warmer and quicker to recover
var cold_mult: float = 1.0             ## 1.0 with no gear; coats and parkas lower it
var outside_cold: float = 1.0          ## 1.0 is the plain winter day; blizzards and deep winter raise it

const FUEL_PER_LOG := 60.0
const FUEL_PER_PIECE := 30.0           ## one split piece of firewood; a log splits into two
const FUEL_MAX := 480.0
const COLD_DRAIN := 0.14               ## warmth lost per minute outside with no gear (forgiving)
const WARM_GAIN := 1.6                 ## warmth gained per minute by a fire / indoors with a fire
const HUNGER_DRAIN := 0.07             ## about 100 over a day
const STAMINA_REGEN := 9.0             ## per second

func day() -> int:
	return int(minutes / DAY_MIN)

func time_of_day() -> float:
	return fposmod(minutes, DAY_MIN)

## How deep into winter it is, 0 on day 0 to 1 on day 30, then it stays there (the cold deepens, then plateaus).
func winter() -> float:
	return minf(1.0, day() / 30.0)

## The days shorten: sunrise slips from 07:00 to 08:00 and sunset from 18:00 to 16:00 over the first thirty days.
func sunrise_for_day(d: int) -> float:
	return SUNRISE + 60.0 * minf(1.0, d / 30.0)

func sunset_for_day(d: int) -> float:
	return SUNSET - 120.0 * minf(1.0, d / 30.0)

func sunrise() -> float:
	return sunrise_for_day(day())

func sunset() -> float:
	return sunset_for_day(day())

## The plain outdoor cold of the season: 1.0 early on, 1.8 from day 30. Weather multiplies it.
func base_cold() -> float:
	return 1.0 + 0.8 * winter()

func is_night() -> bool:
	var t := time_of_day()
	return t < sunrise() or t > sunset()

## 0 at night, 1 at noon, shaped for the sky.
func daylight() -> float:
	var t := time_of_day()
	if t < sunrise() or t > sunset():
		return 0.0
	return sin(PI * (t - sunrise()) / (sunset() - sunrise()))

func clock_text() -> String:
	var t := int(time_of_day())
	return "%02d:%02d" % [t / 60, t % 60]

func furnace_burning() -> bool:
	return fuel > 0.0

func add_log() -> bool:
	if fuel + FUEL_PER_LOG > fuel_max + 0.01:
		return false
	fuel += FUEL_PER_LOG
	return true

## Puts one split piece of firewood in the furnace. False when it is already full.
func add_piece() -> bool:
	if fuel + FUEL_PER_PIECE > fuel_max + 0.01:
		return false
	fuel += FUEL_PER_PIECE
	return true

func eat(amount: float) -> void:
	hunger = minf(100.0, hunger + amount)

## Spends stamina if there is enough; false when too tired.
func spend_stamina(cost: float) -> bool:
	if stamina < cost:
		return false
	stamina -= cost
	hunger = maxf(0.0, hunger - cost * 0.02)    ## heavy work makes you hungrier
	return true

## One step of real time (dt seconds). `warm` is true when the player stands where a fire warms them.
func step(dt: float, warm: bool, moving: bool = false) -> void:
	var mins := dt
	minutes += mins
	if fuel > 0.0:
		fuel = maxf(0.0, fuel - mins * fuel_rate)
	hunger = maxf(0.0, hunger - HUNGER_DRAIN * mins)
	if buff > 0.0:
		buff = maxf(0.0, buff - mins)
	var regen := STAMINA_REGEN * dt * (1.2 if buff > 0.0 else 1.0)
	if hunger < 30.0:
		regen *= 0.5
	stamina = minf(100.0, stamina + regen)
	if warm:
		warmth = minf(100.0, warmth + WARM_GAIN * warm_mult * mins)
	else:
		var drain := COLD_DRAIN * outside_cold * cold_mult * mins
		if buff > 0.0:
			drain *= 0.8
		if hunger < 30.0:
			drain *= 1.5
		if is_night():
			drain *= 1.4
		warmth = maxf(0.0, warmth - drain)

var last_night_cold: bool = false      ## the fire died in the night and you woke freezing

## "" when you may sleep now, else why not: "cold" (warm up first) or "early" (not tired yet).
func can_sleep() -> String:
	if warmth < 50.0:
		return "cold"
	var t := time_of_day()
	if t >= sunset() - 60.0 or t < sunrise():
		return ""
	if stamina < 30.0:
		return ""                            ## worn out: a nap
	return "early"

## Sleep through the night (from 17:00 to 07:00) or, if worn out in the day, a three hour nap. The night is played out in steps: the furnace burns
## at half rate, you get hungry, you stay warm as long as there is fire and slowly freeze when there is not.
func sleep() -> bool:
	if can_sleep() != "":
		return false
	var t := time_of_day()
	var night := t >= sunset() - 60.0 or t < sunrise()
	var span := 180.0
	if night:
		span = (sunrise() - t) if t < sunrise() else DAY_MIN - t + sunrise_for_day(day() + 1)
	var left := span
	while left > 0.0:
		var step := minf(10.0, left)
		left -= step
		minutes += step
		fuel = maxf(0.0, fuel - step * 0.5 * fuel_rate)
		hunger = maxf(0.0, hunger - step * HUNGER_DRAIN * 0.5)
		if fuel > 0.0:
			warmth = minf(100.0, warmth + WARM_GAIN * warm_mult * step * 0.5)
		else:
			warmth = maxf(0.0, warmth - COLD_DRAIN * 1.4 * cold_mult * 0.8 * step)
	buff = maxf(0.0, buff - span)
	last_night_cold = warmth < 30.0
	if last_night_cold:
		warmth = maxf(warmth, 8.0)
		stamina = minf(stamina, 45.0)
	elif night:
		stamina = 100.0
		hunger = minf(hunger, 30.0)         ## you wake up hungry: breakfast in town is the morning ritual
		if sleep_buff > 0.0:
			buff = maxf(buff, sleep_buff)
	else:
		stamina = minf(100.0, stamina + 40.0)
	return true

## The player collapsed from the cold: a day passes (to the next dawn, at least six hours), the furnace burns down, and you wake by the bed, cold.
## Returns the minutes that passed.
func collapse() -> float:
	var t := time_of_day()
	var span := (sunrise() - t) if t < sunrise() else DAY_MIN - t + sunrise_for_day(day() + 1)
	if span < 360.0:
		span += DAY_MIN
	minutes += span
	fuel = maxf(0.0, fuel - span * 0.5 * fuel_rate)
	hunger = maxf(0.0, hunger - 20.0)
	buff = 0.0
	warmth = 40.0
	stamina = 50.0
	return span
