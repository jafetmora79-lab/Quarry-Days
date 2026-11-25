extends RefCounted
class_name Economy
## Money, what the player owns, and what the shops sell. No nodes in here, so tests can drive it directly.
## The point of the game is the house: cabin projects are the big goals and the big costs. Gear is a small side thing.

const LOG_PRICE := 8
const PIECE_PRICE := 5                   ## a split piece sells for a bit more than half a log: splitting pays
const BREAKFAST_PRICE := 12
const FUEL_PRICE := 2                   ## per litre at the pumps
const FLARE_PRICE := 14                 ## a signal flare: burns about 50 s and keeps wolves and bears away
const GENPARTS_PRICE := 600             ## parts for the old generator in the shelter (sold once you have found the hatch)
const SPRAY_PRICE := 40                 ## bear spray: one can, one blast
const JERRY_PRICE := 18                  ## a can that holds 8 litres
const OVER_QUOTA := 0.3                  ## what the mill pays past its daily limit

var money: int = 25
var owned: Dictionary = {}               ## item id -> true
var trust: int = 0                       ## diner visits, one per day at most
var last_visit_day: int = -1
var sold_today: int = 0
var sold_day: int = -1
var jerry: int = 0                       ## full jerry cans you carry (R next to the truck pours one in)
var flares: int = 0                      ## signal flares you carry (F lights one)
var sprays: int = 0                      ## cans of bear spray you carry (G sprays)
var planks: int = 0                      ## planks sawn from your logs, kept at the sawmill; projects use them up

## When each shop is open, in minutes from midnight: [from, until).
const HOURS := {"diner": [360, 720], "sawmill": [480, 1020], "tools": [480, 1020], "clothing": [540, 1020], "furniture": [540, 1020]}

## shop id -> items. `requires` is an item id (or a list of them) that must be owned first. kind: "project" (the house) or "item".
const CATALOG := {
	"tools": [
		{"id": "shovel", "name": "Snow shovel", "price": 30, "desc": "For digging out the road. The storm buried it overnight."},
		{"id": "chains", "name": "Snow chains", "price": 260, "desc": "For the truck: a storm slows it half as much."},
		{"id": "plough", "name": "Plough blade", "price": 540, "desc": "For the truck: drive straight through snow drifts. Fallen trees still need the axe."},
		{"id": "engine1", "name": "Tuned engine", "price": 380, "desc": "For the truck: pulls harder and tops out 15% faster."},
		{"id": "engine2", "name": "Big engine", "price": 1100, "desc": "For the truck: a proper work engine, 30% faster than stock.", "requires": "engine1"},
		{"id": "carrier", "name": "Log carrier", "price": 180, "desc": "Straps for hauling: carry six logs instead of three."},
		{"id": "felling_axe", "name": "Felling axe", "price": 320, "desc": "Bites deeper: trees fall in fewer swings and each swing tires you less."},
		{"id": "maul", "name": "Splitting maul", "price": 260, "desc": "Splits firewood with half the effort.", "requires": "workshop"},
	],
	"clothing": [
		{"id": "hat", "name": "Wool hat", "price": 90, "desc": "Lose warmth about 10% slower."},
		{"id": "gloves", "name": "Lined gloves", "price": 130, "desc": "Lose warmth 8% slower, and swinging an axe tires you 10% less."},
		{"id": "boots", "name": "Insulated boots", "price": 190, "desc": "Lose warmth 10% slower and get wet a third more slowly."},
		{"id": "coat", "name": "Wool coat", "price": 220, "desc": "You lose warmth about 30% slower outside."},
		{"id": "parka", "name": "Insulated parka", "price": 700, "desc": "Lose warmth 55% slower.", "requires": "coat"},
		{"id": "arctic", "name": "Arctic gear", "price": 1700, "desc": "Lose warmth 75% slower.", "requires": "parka"},
	],
	"furniture": [
		{"id": "seal", "kind": "project", "planks": 8, "name": "Seal the cabin", "price": 450, "desc": "Chink the gaps between the logs. The furnace burns 15% less wood."},
		{"id": "insul", "kind": "project", "planks": 12, "name": "Insulate the walls", "price": 1100, "desc": "Real insulation. The furnace burns 30% less wood.", "requires": "seal"},
		{"id": "windows", "kind": "project", "planks": 10, "name": "Double-glazed windows", "price": 1400, "desc": "Furnace burns 40% less, and the room warms you faster.", "requires": "insul"},
		{"id": "furnace2", "kind": "project", "name": "Cast-iron furnace", "price": 1900, "desc": "Holds sixteen hours of firewood instead of eight.", "requires": "seal"},
		{"id": "porch", "kind": "project", "planks": 24, "name": "Porch and woodshed", "price": 900, "desc": "A covered porch and a woodshed. Carry twelve pieces of firewood instead of eight."},
		{"id": "workshop", "kind": "project", "planks": 16, "name": "Workshop bench", "price": 2400, "desc": "A proper bench and a vise: every log splits into three pieces. Also unlocks the splitting maul.", "requires": "porch"},
		{"id": "cellar", "kind": "project", "planks": 20, "name": "Root cellar", "price": 2800, "desc": "Cold storage under the yard. Three more cans of food to fall back on.", "requires": "seal"},
		{"id": "bedroom", "kind": "project", "planks": 40, "name": "Bedroom extension", "price": 3600, "desc": "A real bed in a warm room. You wake rested: warm and quick for hours.", "requires": "insul"},
		{"id": "lodge", "kind": "project", "planks": 60, "name": "The lodge", "price": 6500, "desc": "Finish the whole house: stone chimney, string lights and a name on the door.", "requires": ["bedroom", "workshop", "windows", "cellar"]},
		{"id": "clock", "name": "Wall clock", "price": 90, "desc": "A clock on the cabin wall, so you always know the hour."},
		{"id": "rug", "name": "Wool rug", "price": 140, "desc": "A rug for the floor. Warm underfoot."},
		{"id": "lamp", "name": "Table lamp", "price": 160, "desc": "A warm lamp on the table."},
		{"id": "shelf", "name": "Book shelf", "price": 220, "desc": "A shelf with a few books."},
		{"id": "radio", "name": "Radio", "price": 300, "desc": "Crackly music, and one day the weather forecast."},
		{"id": "armchair", "name": "Armchair", "price": 420, "desc": "A place to sit by the furnace."},
	],
}

func has(id: String) -> bool:
	return owned.has(id)

func season(day: int) -> float:
	return 1.0 + minf(0.5, day * 0.015)      ## firewood prices creep up through winter, then hold

func log_price(day: int) -> int:
	return int(round(LOG_PRICE * season(day)))

func piece_price(day: int) -> int:
	return int(round(PIECE_PRICE * season(day)))

## How much the sawmill takes each day at full price. The diner owner vouches for you as you become a regular.
func quota() -> int:
	return 10 + mini(20, trust * 2)

func mill_left(day: int) -> int:
	if day != sold_day:
		return quota()
	return maxi(0, quota() - sold_today)

## Pays for `units` at `price` each, counting what the mill already took today. Returns the money.
func mill_pay(units: int, price: int, day: int) -> int:
	if day != sold_day:
		sold_day = day
		sold_today = 0
	var full := maxi(0, mini(units, quota() - sold_today))
	var rest := units - full
	sold_today += units
	return full * price + int(round(rest * price * OVER_QUOTA))

func axe_damage() -> float:
	return 35.0 if has("felling_axe") else 25.0

func axe_cost() -> float:
	return (6.0 if has("felling_axe") else 8.0) * (0.9 if has("gloves") else 1.0)       ## gloves: a better grip, less effort

func split_cost() -> float:
	return 4.0 if has("maul") else 8.0

func split_yield() -> int:
	return 3 if has("workshop") else 2

func log_cap() -> int:
	return 6 if has("carrier") else 3

func firewood_cap() -> int:
	return 12 if has("porch") else 8

## How much of the cold gets through: 1.0 with no gear.
func cold_mult() -> float:
	var m := 1.0
	if has("arctic"):
		m = 0.25
	elif has("parka"):
		m = 0.45
	elif has("coat"):
		m = 0.7
	if has("hat"):
		m *= 0.9                              ## a wool hat: a lot of heat goes out of the head
	if has("gloves"):
		m *= 0.92
	if has("boots"):
		m *= 0.9
	return m

## Boots keep snow out: you get wet a third more slowly.
func wet_mult() -> float:
	return 0.7 if has("boots") else 1.0

## How fast the furnace eats wood: 1.0 is the bare cabin.
func fuel_rate() -> float:
	if has("windows"):
		return 0.6
	if has("insul"):
		return 0.7
	if has("seal"):
		return 0.85
	return 1.0

func fuel_max() -> float:
	return 960.0 if has("furnace2") else 480.0

func warm_mult() -> float:
	return 1.2 if has("windows") else 1.0

func sleep_buff() -> float:
	return 300.0 if has("bedroom") else 0.0

func is_open(shop: String, minute_of_day: float) -> bool:
	if not HOURS.has(shop):
		return true
	var h: Array = HOURS[shop]
	return minute_of_day >= float(h[0]) and minute_of_day < float(h[1])

func hours_text(shop: String) -> String:
	if not HOURS.has(shop):
		return ""
	var h: Array = HOURS[shop]
	return "%d:00 - %d:00" % [int(h[0]) / 60, int(h[1]) / 60]

func find(id: String) -> Dictionary:
	for shop in CATALOG:
		for it: Dictionary in CATALOG[shop]:
			if it["id"] == id:
				return it
	return {}

func requires(it: Dictionary) -> Array:
	var r = it.get("requires", [])
	if r is String:
		return [r]
	return r

func missing(it: Dictionary) -> Array:
	var out: Array = []
	for id in requires(it):
		if not has(str(id)):
			out.append(str(id))
	return out

## The items of one shop that can still be bought (not owned) with their lock state.
func listing(shop: String) -> Array:
	var out: Array = []
	for it: Dictionary in CATALOG.get(shop, []):
		if has(it["id"]):
			continue
		var e := it.duplicate()
		e["locked"] = not missing(it).is_empty()
		out.append(e)
	return out

## "ok", "poor", "owned", "locked" or "unknown".
func buy(id: String) -> String:
	var it := find(id)
	if it.is_empty():
		return "unknown"
	if has(id):
		return "owned"
	if not missing(it).is_empty():
		return "locked"
	var price: int = it["price"]
	var need_planks: int = it.get("planks", 0)
	if money < price:
		return "poor"
	if planks < need_planks:
		return "planks"
	money -= price
	planks -= need_planks
	owned[id] = true
	return "ok"

func to_dict() -> Dictionary:
	return {"money": money, "owned": owned.keys(), "trust": trust, "last_visit_day": last_visit_day, "sold_today": sold_today, "sold_day": sold_day, "planks": planks, "jerry": jerry, "flares": flares, "sprays": sprays}

func from_dict(d: Dictionary) -> void:
	money = int(d.get("money", 25))
	owned.clear()
	for k in d.get("owned", []):
		owned[str(k)] = true
	trust = int(d.get("trust", 0))
	last_visit_day = int(d.get("last_visit_day", -1))
	sold_today = int(d.get("sold_today", 0))
	sold_day = int(d.get("sold_day", -1))
	planks = int(d.get("planks", 0))
	jerry = int(d.get("jerry", 0))
	flares = int(d.get("flares", 0))
	sprays = int(d.get("sprays", 0))

## What the diner owner says as you become a regular. He knew the land's first owner as a boy.
const OWNER_LINES: Array[String] = [
	"Morning. Eggs, toast, coffee. Sit anywhere. You're the one who bought the old Harlan land up the mountain?",
	"Back again. Good. Nobody makes it through a winter up there on cold beans.",
	"That cabin has stood empty for a long time. Folks in town never talked much about it.",
	"My father used to say the first owner was a careful man. Built things to last. Dug a lot.",
	"You keep that furnace burning, you hear? It gets properly cold up there.",
	"The old man came down every Saturday for pie. Always asked the same thing: whether it had snowed on the ridge yet.",
	"When I was a kid I followed him up the mountain once. He chased me off before I saw anything. Told me the ground was no place to play.",
	"There was a hatch, I think. In the forest. I never told anyone. I was ten, and I was scared of it.",
	"Maybe one day you'll find it. Maybe it's better you do. The old man left things up there, and I think he wanted them found.",
]

func owner_line() -> String:
	var i := clampi(trust - 1, 0, OWNER_LINES.size() - 1)
	return OWNER_LINES[i]
