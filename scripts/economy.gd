extends RefCounted
class_name Economy
## Money, what the player owns, and what the shops sell. No nodes in here, so tests can drive it directly.

const LOG_PRICE := 25
const PIECE_PRICE := 14                  ## a split piece sells for a bit more than half a log: splitting pays
const BREAKFAST_PRICE := 10

var money: int = 40
var owned: Dictionary = {}               ## item id -> true
var trust: int = 0                       ## diner visits, one per day at most
var last_visit_day: int = -1

## shop id -> items. `requires` is an item id that must be owned first.
const CATALOG := {
	"tools": [
		{"id": "felling_axe", "name": "Felling axe", "price": 140, "desc": "Bites deeper: trees fall in fewer swings and each swing tires you less."},
		{"id": "maul", "name": "Splitting maul", "price": 110, "desc": "Splits firewood with half the effort."},
		{"id": "carrier", "name": "Log carrier", "price": 70, "desc": "Straps for hauling: carry six logs instead of three."},
	],
	"clothing": [
		{"id": "coat", "name": "Wool coat", "price": 100, "desc": "You lose warmth about 30% slower outside."},
		{"id": "parka", "name": "Insulated parka", "price": 260, "desc": "Lose warmth 55% slower.", "requires": "coat"},
		{"id": "arctic", "name": "Arctic gear", "price": 650, "desc": "Lose warmth 75% slower.", "requires": "parka"},
	],
	"furniture": [
		{"id": "clock", "name": "Wall clock", "price": 45, "desc": "A clock on the cabin wall, so you always know the hour."},
		{"id": "rug", "name": "Wool rug", "price": 60, "desc": "A rug for the floor. Warm underfoot."},
		{"id": "lamp", "name": "Table lamp", "price": 80, "desc": "A warm lamp on the table."},
		{"id": "shelf", "name": "Book shelf", "price": 90, "desc": "A shelf with a few books."},
		{"id": "radio", "name": "Radio", "price": 120, "desc": "Crackly music, and one day the weather forecast."},
		{"id": "armchair", "name": "Armchair", "price": 160, "desc": "A place to sit by the furnace."},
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

func axe_damage() -> float:
	return 35.0 if has("felling_axe") else 25.0

func axe_cost() -> float:
	return 6.0 if has("felling_axe") else 8.0

func split_cost() -> float:
	return 4.0 if has("maul") else 8.0

func log_cap() -> int:
	return 6 if has("carrier") else 3

## How much of the cold gets through: 1.0 with no gear.
func cold_mult() -> float:
	if has("arctic"):
		return 0.25
	if has("parka"):
		return 0.45
	if has("coat"):
		return 0.7
	return 1.0

func find(id: String) -> Dictionary:
	for shop in CATALOG:
		for it: Dictionary in CATALOG[shop]:
			if it["id"] == id:
				return it
	return {}

## The items of one shop that can still be bought (not owned) with their lock state.
func listing(shop: String) -> Array:
	var out: Array = []
	for it: Dictionary in CATALOG.get(shop, []):
		if has(it["id"]):
			continue
		var e := it.duplicate()
		e["locked"] = it.has("requires") and not has(it["requires"])
		out.append(e)
	return out

## "ok", "poor", "owned", "locked" or "unknown".
func buy(id: String) -> String:
	var it := find(id)
	if it.is_empty():
		return "unknown"
	if has(id):
		return "owned"
	if it.has("requires") and not has(it["requires"]):
		return "locked"
	var price: int = it["price"]
	if money < price:
		return "poor"
	money -= price
	owned[id] = true
	return "ok"

func to_dict() -> Dictionary:
	return {"money": money, "owned": owned.keys(), "trust": trust, "last_visit_day": last_visit_day}

func from_dict(d: Dictionary) -> void:
	money = int(d.get("money", 40))
	owned.clear()
	for k in d.get("owned", []):
		owned[str(k)] = true
	trust = int(d.get("trust", 0))
	last_visit_day = int(d.get("last_visit_day", -1))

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
