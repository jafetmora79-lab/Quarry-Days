extends Control
class_name ShopMenu
## The window you get when you talk to someone behind a counter: buy things, sell logs, order breakfast. The game does the actual work
## (`shop_action`); this only shows the choices and the result. Esc closes it.

signal closed

var game: Node
var shop: String = ""
var title_label: Label
var money_label: Label
var message_label: Label
var list_box: VBoxContainer
var scroll: ScrollContainer
var message: String = ""

const TITLES := {
	"diner": "DINER",
	"sawmill": "SAWMILL",
	"tools": "TOOLS & SAWS",
	"clothing": "CLOTHING",
	"furniture": "FURNITURE",
}

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.09, 0.08, 0.96)
	sb.border_color = Color(0.75, 0.6, 0.35)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)
	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 26)
	title_label.add_theme_color_override("font_color", Color(0.98, 0.88, 0.6))
	vb.add_child(title_label)
	money_label = Label.new()
	money_label.add_theme_font_size_override("font_size", 18)
	money_label.add_theme_color_override("font_color", Color(0.7, 0.95, 0.6))
	vb.add_child(money_label)
	message_label = Label.new()
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.custom_minimum_size = Vector2(600, 0)
	message_label.add_theme_font_size_override("font_size", 16)
	message_label.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8))
	vb.add_child(message_label)
	vb.add_child(HSeparator.new())
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 300)
	vb.add_child(scroll)
	list_box = VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 6)
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list_box)
	vb.add_child(HSeparator.new())
	var close := Button.new()
	close.text = "Leave (Esc)"
	close.pressed.connect(close_menu)
	vb.add_child(close)

func open_shop(shop_id: String, g: Node, greeting: String = "") -> void:
	shop = shop_id
	game = g
	message = greeting
	visible = true
	_refresh()

func close_menu() -> void:
	if not visible:
		return
	visible = false
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_menu()
		get_viewport().set_input_as_handled()

func _row(text: String, sub: String, enabled: bool, action: String) -> void:
	var box := VBoxContainer.new()
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(func() -> void:
		message = game.shop_action(shop, action)
		_refresh())
	box.add_child(b)
	if sub != "":
		var l := Label.new()
		l.text = sub
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", Color(0.7, 0.68, 0.62))
		box.add_child(l)
	list_box.add_child(box)

func _header(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color(0.98, 0.78, 0.45))
	list_box.add_child(l)

func _refresh() -> void:
	for c in list_box.get_children():
		c.queue_free()
	title_label.text = TITLES.get(shop, shop.to_upper())
	var econ: Economy = game.econ
	scroll.custom_minimum_size = Vector2(0, 400 if shop == "furniture" else 300)
	scroll.scroll_vertical = 0
	money_label.text = "Money: $%d" % econ.money
	message_label.text = message
	if shop == "sawmill":
		var day: int = game.s.day()
		var lp := econ.log_price(day)
		var pp := econ.piece_price(day)
		var logs: int = game.mill_logs()
		var pieces: int = game.firewood
		var left := econ.mill_left(day)
		var note := Label.new()
		note.text = "The mill takes %d more at full price today. After that it only pays a third. Talk to the diner owner: the more he vouches for you, the more it takes." % left
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size = Vector2(600, 0)
		note.add_theme_font_size_override("font_size", 13)
		note.add_theme_color_override("font_color", Color(0.85, 0.8, 0.6))
		list_box.add_child(note)
		_row("Saw logs into planks  (%d logs make %d planks)" % [logs, logs * 2], "Planks stay at the mill. You use them up on cabin projects at the furniture store.   Stock: %d planks." % econ.planks, logs > 0, "saw_logs")
		_row("Sell logs  (%d)   $%d each" % [logs, lp], "", logs > 0, "sell_logs")
		_row("Sell firewood  (%d)   $%d each" % [pieces, pp], "Split firewood sells for more per log than whole logs.", pieces > 0, "sell_pieces")
		_row("Sell everything", "", logs + pieces > 0, "sell_all")
	elif shop == "diner":
		var free := econ.money < Economy.BREAKFAST_PRICE
		_row("Breakfast   $%d" % Economy.BREAKFAST_PRICE if not free else "Breakfast   (on the house today)", "Eggs, bacon, toast and coffee. Fills your belly, and keeps you warm for hours.", true, "breakfast")
	else:
		if shop == "tools":
			_header("FUEL")
			var near: bool = game.truck_at_pumps()
			var liters: int = int(Truck.TANK - game.truck.fuel)
			_row("Fill the truck's tank   (%d L, $%d)" % [liters, liters * Economy.FUEL_PRICE], "Park the truck by the pumps outside first." if not near else "The tank holds %d L; it has %d L." % [int(Truck.TANK), int(game.truck.fuel)], near and liters > 0 and econ.money >= Economy.FUEL_PRICE, "fuel_fill")
			_row("Jerry can   (8 L)   $%d" % Economy.JERRY_PRICE, "Carry it and press R next to the truck to pour it in.   You have %d." % econ.jerry, econ.money >= Economy.JERRY_PRICE, "jerry")
			_header("SAFETY")
			_row("Signal flare   $%d" % Economy.FLARE_PRICE, "Press F to light one. It burns about 50 seconds and wolves and bears will not come near it.   You have %d." % econ.flares, econ.money >= Economy.FLARE_PRICE, "flare")
			_row("Bear spray   $%d" % Economy.SPRAY_PRICE, "Press G to spray whatever is straight ahead, within 9 metres. One blast.   You have %d." % econ.sprays, econ.money >= Economy.SPRAY_PRICE, "spray")
			if econ.has("found_shelter") and not econ.has("genparts"):
				_row("Generator parts   $%d" % Economy.GENPARTS_PRICE, "A belt, plugs, a carburettor and gaskets: enough to get an old generator turning.", econ.money >= Economy.GENPARTS_PRICE, "genparts")
			_header("TOOLS")
		var items := econ.listing(shop)
		if items.is_empty():
			var l := Label.new()
			l.text = "You've bought everything here."
			list_box.add_child(l)
		for kind in ["project", "item"]:
			var group: Array = items.filter(func(it: Dictionary) -> bool: return it.get("kind", "item") == kind)
			if group.is_empty():
				continue
			if shop == "furniture":
				_header("CABIN PROJECTS" if kind == "project" else "FURNITURE AND COMFORT")
			for it: Dictionary in group:
				var locked: bool = it["locked"]
				var price: int = it["price"]
				var pl: int = it.get("planks", 0)
				var txt := "%s   $%d" % [it["name"], price]
				if pl > 0:
					txt += " + %d planks" % pl
				var sub: String = it["desc"]
				if locked:
					var names: Array = []
					for id in econ.missing(it):
						names.append(String(econ.find(id).get("name", id)))
					sub = "Needs: %s.  %s" % [", ".join(names), sub]
				_row(txt, sub, not locked and econ.money >= price and econ.planks >= pl, it["id"])
