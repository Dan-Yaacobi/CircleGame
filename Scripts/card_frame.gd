class_name CardFrame extends Node

## The full-screen scratch card the level is played on (portrait 1080x1920).
## The card art sits behind the play field; the gray scratch area is fitted
## into WINDOW_RECT in the bottom half. The HUD is part of the card itself:
## title ribbon, the pot your coins fly into, the cash out ticket, the slots
## that fill as you find symbols, and the balance printed in the footer.
##
## Art is made by Tools/card_art/gen_card_art.py — its layout constants
## (art px) are these rects / 4.

## The play field's on-screen area: the inside of the cream window.
const WINDOW_RECT := Rect2(96, 920, 888, 832)

const BANNER_RECT := Rect2(76, 842, 928, 46)  # the "SCRATCH HERE" strip

const PANEL_TAB_RECT := Rect2(434, 490, 214, 46)  # the panel's "HOW TO PLAY" tab

const ABILITIES_RECT := Rect2(84, 212, 330, 204)  # left of the emblem

const SOCKET_PRIZE: Texture2D = preload("res://Assets/Cards/SocketPrize.png")
const SOCKET_SKULL: Texture2D = preload("res://Assets/Cards/SocketSkull.png")
const LIGHTS_A: Texture2D = preload("res://Assets/Cards/LightsA.png")
const LIGHTS_B: Texture2D = preload("res://Assets/Cards/LightsB.png")
const SOCKET_SIZE := 96.0  # 24 art px at 4x
const SHEET: Texture2D = preload("res://Assets/Prizes.png")
const SHEET_FRAMES := 6
const POT_SHEET: Texture2D = preload("res://Assets/Cards/Pot.png")
const POT_FRAMES := 3  # empty, some coins, overflowing
const POT_FULL := 20  # dollars from which the pot is drawn overflowing
const TIME_LOW := 3  # seconds from which the countdown is urgent
const GHOST := Color(0.35, 0.27, 0.19, 0.3)  # an unfound prize, printed faintly in its slot

@onready var frame_rect: TextureRect = $Art/Frame
@onready var lights_rect: TextureRect = $Art/Lights
@onready var title_label: Label = $HUD/Root/Title
@onready var pot_art: TextureRect = $HUD/Root/PotArt
@onready var pot_label: Label = $HUD/Root/PotAmount
@onready var bonus_label: Label = $HUD/Root/Bonus
@onready var cash_out_button: Button = $HUD/Root/CashOutButton
@onready var rules: Control = $HUD/Root/Rules
@onready var match_slots: HBoxContainer = $HUD/Root/Rules/MatchSlots
@onready var avoid_slots: HBoxContainer = $HUD/Root/Rules/AvoidSlots
@onready var balance_label: Label = $HUD/Root/Balance
@onready var stamp: Label = $HUD/Root/Stamp
@onready var next_button: Button = $HUD/Root/NextButton
@onready var restart_button: Button = $HUD/Root/RestartButton

## Seconds between marquee light swaps; faster once the card is won.
@export var lights_interval: float = 0.45
var _lights_time: float = 0.0
var _lights_on_a: bool = true

var _pot_shown: int = 0  # what the pot's label says; coins still in the air come later
var _bonus_shown: int = 1

var _ability_list: AbilityList
var _banner: Label
var _rules_box: VBoxContainer
var _timer_label: Label  # bonus cards only
var _last_second: int = -1

var _slots: Dictionary[int, TextureRect] = {}  # PrizeType.frame -> its slot
var _bad_slots: Array = []


func _ready() -> void:
	stamp.hide()
	next_button.hide()
	restart_button.hide()
	GlobalVariables.money_changed.connect(_on_money_changed)
	balance_label.text = "$%d" % GlobalVariables.money
	bonus_label.hide()
	_show_pot(0)


func _process(delta: float) -> void:
	_lights_time += delta
	if _lights_time >= lights_interval:
		_lights_time = 0.0
		_lights_on_a = not _lights_on_a
		lights_rect.texture = LIGHTS_A if _lights_on_a else LIGHTS_B


## Theme art and title.
func setup(frame_texture: Texture2D, title: String) -> void:
	if frame_texture:
		frame_rect.texture = frame_texture
	title_label.text = title.to_upper()


## Builds the slot rows: one slot per good symbol, worst to best, that counts
## how many you found, and `to_lose` skull slots. Each shows its symbol
## faintly until found.
func build_slots(types: Array[PrizeType], to_lose: int) -> void:
	for child in match_slots.get_children() + avoid_slots.get_children():
		child.queue_free()
	_slots.clear()
	_bad_slots.clear()
	for type in types:
		var slot := _make_slot(match_slots, SOCKET_PRIZE, icon_for(type.frame))
		_add_count(slot)
		_slots[type.frame] = slot
	for n in to_lose:
		_bad_slots.append(_make_slot(avoid_slots, SOCKET_SKULL, icon_for(Prize.SKULL_FRAME)))


# The "x2" in a slot's corner.
func _add_count(slot: TextureRect) -> void:
	var count := Label.new()
	count.name = "Count"
	count.add_theme_font_size_override("font_size", 46)
	count.add_theme_color_override("font_color", Color.WHITE)
	count.add_theme_color_override("font_outline_color", Color(0.07, 0.05, 0.09))
	count.add_theme_constant_override("outline_size", 14)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	count.offset_right = 10
	count.offset_bottom = 14
	slot.add_child(count)


func _make_slot(row: HBoxContainer, socket: Texture2D, icon: Texture2D) -> TextureRect:
	var slot := TextureRect.new()
	slot.texture = socket
	slot.custom_minimum_size = Vector2.ONE * SOCKET_SIZE
	slot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	slot.stretch_mode = TextureRect.STRETCH_SCALE
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(slot)
	if icon:
		var art := TextureRect.new()
		art.name = "Icon"
		art.texture = icon
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.offset_left = 16
		art.offset_top = 16
		art.offset_right = -16
		art.offset_bottom = -16
		art.modulate = GHOST
		slot.add_child(art)
	return slot


## The slot a found symbol flies to: its kind's own slot, or the next free
## skull slot (null if they're all taken).
func reserve_slot(id: int, bad: bool) -> TextureRect:
	if not bad:
		return _slots.get(id)
	for slot: TextureRect in _bad_slots:
		if slot.get_meta("reserved", false):
			continue
		slot.set_meta("reserved", true)
		return slot
	return null


## A symbol landed in its slot. From three of a kind the count turns gold.
func fill_slot(slot: TextureRect) -> void:
	var found: int = slot.get_meta("found", 0) + 1
	slot.set_meta("found", found)
	(slot.get_node("Icon") as TextureRect).modulate = Color.WHITE
	var count := slot.get_node_or_null("Count") as Label
	if count:
		count.text = "x%d" % found
		if Pot.set_bonus(found) > 1:
			count.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	slot.pivot_offset = slot.size / 2.0
	_pop(slot, 1.45, 0.3)


# --- Abilities -----------------------------------------------------------

## Lists the abilities in play beside the emblem.
func show_abilities(abilities: Array[AbilityType]) -> void:
	if _ability_list:
		_ability_list.queue_free()
	_ability_list = AbilityList.new()
	_ability_list.compact = true
	_ability_list.position = ABILITIES_RECT.position
	_ability_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$HUD/Root.add_child(_ability_list)
	$HUD/Root.move_child(_ability_list, 0)
	_ability_list.show_abilities(abilities, ABILITIES_RECT.size)


## A message over the "SCRATCH HERE" strip.
func show_banner(text: String) -> void:
	if not _banner:
		_banner = Label.new()
		_banner.position = BANNER_RECT.position
		_banner.size = BANNER_RECT.size
		_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_banner.add_theme_font_size_override("font_size", 46)
		_banner.add_theme_color_override("font_color", Color(0.23, 0.13, 0.03))
		var box := PixelBox.new()
		box.bg_color = Color(1.0, 0.85, 0.35)
		box.border_color = Color(1.0, 0.85, 0.35)
		box.corner = 1
		_banner.add_theme_stylebox_override("normal", box)
		$HUD/Root.add_child(_banner)
	_banner.text = text
	_banner.show()


func hide_banner() -> void:
	if _banner:
		_banner.hide()


# --- Bonus cards -----------------------------------------------------------

## No skulls and no cashing out: a countdown takes their place in the panel.
func show_as_bonus(seconds: float) -> void:
	cash_out_button.hide()
	avoid_slots.hide()
	($HUD/Root/Rules/AvoidLabel as Label).text = "TIME\nLEFT"
	_timer_label = Label.new()
	_timer_label.position = avoid_slots.position + Vector2(0, -16)
	_timer_label.size = Vector2(312, 128)
	_timer_label.pivot_offset = _timer_label.size / 2.0
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_timer_label.add_theme_font_size_override("font_size", 128)
	_timer_label.add_theme_color_override("font_color", Color(0.35, 0.27, 0.19))
	rules.add_child(_timer_label)
	set_time_left(seconds)


## Turns red and pops every second near the end.
func set_time_left(seconds: float) -> void:
	_timer_label.text = "%.1f" % seconds
	var whole := ceili(seconds)
	if whole <= TIME_LOW and whole > 0 and whole != _last_second:
		_timer_label.add_theme_color_override("font_color", Color(0.8, 0.1, 0.12))
		_pop(_timer_label, 1.35, 0.25)
	_last_second = whole


# --- Ability tickets -------------------------------------------------------

## No pot, no symbols and no cashing out: the card only hides an ability. The
## how-to-play panel lists the player's abilities instead.
func show_as_ability_ticket(color: Color) -> void:
	pot_art.hide()
	pot_label.hide()
	cash_out_button.hide()
	var tab := Label.new()
	tab.text = "ABILITIES"
	tab.position = PANEL_TAB_RECT.position
	tab.size = PANEL_TAB_RECT.size
	tab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tab.add_theme_font_size_override("font_size", 32)
	tab.add_theme_color_override("font_color", Color(1.0, 0.88, 0.5))
	var box := PixelBox.new()
	box.bg_color = color.darkened(0.75)
	box.border_color = Color(0.85, 0.63, 0.2)
	box.corner = 1
	tab.add_theme_stylebox_override("normal", box)
	$HUD/Root.add_child(tab)


## Lists abilities in the panel.
func show_ticket_abilities(titles: Array[String], colors: Array[Color]) -> void:
	var box := _clear_rules()
	var fitted := AbilityList.fit(titles, title_label.get_theme_font("font"), rules.size, 54, 24, 3, 6, 0.0, false)
	var grid := GridContainer.new()
	grid.columns = fitted.x
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	for i in titles.size():
		var label := _rules_label(titles[i], fitted.y)
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.custom_minimum_size.x = AbilityList.column_width(rules.size, fitted.x)
		label.add_theme_color_override("font_color", colors[i])
		label.add_theme_color_override("font_outline_color", Color(0.07, 0.05, 0.09))
		label.add_theme_constant_override("outline_size", 14)
		grid.add_child(label)


func _clear_rules() -> VBoxContainer:
	for child in rules.get_children():
		child.hide()
	if _rules_box:
		_rules_box.queue_free()
	_rules_box = VBoxContainer.new()
	_rules_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_rules_box.size = rules.size
	_rules_box.add_theme_constant_override("separation", 6)
	rules.add_child(_rules_box)
	return _rules_box


func _rules_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(0.35, 0.27, 0.19))
	return label


# --- The pot -------------------------------------------------------------

## Where flying coins should land, in screen px.
func pot_mouth() -> Vector2:
	return pot_art.get_global_rect().position + pot_art.size * Vector2(0.5, 0.3)


## A flying coin landed in the pot.
func add_to_pot(amount: int) -> void:
	_show_pot(_pot_shown + amount)
	pot_art.pivot_offset = pot_art.size * Vector2(0.5, 1.0)
	pot_art.scale = Vector2(1.12, 0.88)
	create_tween().set_ignore_time_scale().tween_property(pot_art, "scale", Vector2.ONE, 0.2) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pot_label.pivot_offset = pot_label.size / 2.0
	_pop(pot_label, 1.2, 0.15)


## Three skulls: everything in the pot is gone.
func empty_pot() -> void:
	_show_pot(0)
	bonus_label.hide()
	pot_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	pot_label.pivot_offset = pot_label.size / 2.0
	_pop(pot_label, 1.5, 0.35)


func _show_pot(amount: int) -> void:
	_pot_shown = amount
	pot_label.text = "$%d" % amount
	var art := AtlasTexture.new()
	art.atlas = POT_SHEET
	var cell := POT_SHEET.get_size() / Vector2(POT_FRAMES, 1)
	var level := 0 if amount <= 0 else 1 if amount < POT_FULL else 2
	art.region = Rect2(Vector2(cell.x * level, 0), cell)
	pot_art.texture = art


## Puts what leaving now would pay on the cash out ticket, and the set
## bonus next to the emblem.
func set_cash_out(pot: Pot) -> void:
	cash_out_button.text = "CASH OUT $%d" % pot.total() if pot.value > 0 else "WALK AWAY"
	var bonus := pot.multiplier()
	if bonus != _bonus_shown:
		_bonus_shown = bonus
		bonus_label.text = "x%d" % bonus
		bonus_label.show()
		if _ability_list:
			_ability_list.modulate.a = 0.25  # the bonus lands on top of it
		bonus_label.pivot_offset = bonus_label.size / 2.0
		_pop(bonus_label, 2.0, 0.4)


func hide_cash_out() -> void:
	cash_out_button.hide()


func _pop(node: Control, from: float, time: float) -> void:
	node.scale = Vector2.ONE * from
	create_tween().set_ignore_time_scale().tween_property(node, "scale", Vector2.ONE, time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Shakes one slot row side to side (e.g. a skull landing in it).
func shake_row(bad: bool) -> void:
	var row := avoid_slots if bad else match_slots
	var base := row.position
	var tween := create_tween().set_ignore_time_scale()
	for i in 6:
		tween.tween_property(row, "position", base + Vector2(14.0 * (1 if i % 2 == 0 else -1) * (1.0 - i / 6.0), 0), 0.04)
	tween.tween_property(row, "position", base, 0.04)


## Marquee lights race for a moment (a prize was found).
func flash_lights(duration: float = 0.8) -> void:
	var normal := lights_interval
	lights_interval = 0.06
	get_tree().create_timer(duration, true, false, true).timeout.connect(func():
		if lights_interval == 0.06:
			lights_interval = normal)


## Card-art and HUD layers follow the camera's shake so the whole card
## jolts together, not just the play field.
func set_shake_offset(offset: Vector2) -> void:
	$Art.offset = offset
	$HUD.offset = offset


func set_rules_visible(on: bool) -> void:
	rules.visible = on


## Stamps the card with how it ended; a button takes the ticket's place.
func show_result(outcome: ScratchCircle.Outcome, payout: int) -> void:
	var won := payout > 0
	match outcome:
		ScratchCircle.Outcome.CLEARED:
			stamp.text = "CLEARED!"
		ScratchCircle.Outcome.CASHED_OUT:
			stamp.text = "CASHED OUT" if won else "NO LUCK"
		ScratchCircle.Outcome.BUSTED:
			stamp.text = "BUSTED!"
		ScratchCircle.Outcome.TIME_UP:
			stamp.text = "TIME'S UP"
	stamp.add_theme_font_size_override("font_size", 168 if stamp.text.length() <= 8 else 132)
	var ink := Color(0.1, 0.55, 0.2) if won else Color(0.75, 0.1, 0.12)
	stamp.add_theme_color_override("font_color", ink)
	var box := stamp.get_theme_stylebox("normal").duplicate() as PixelBox
	box.border_color = ink
	stamp.add_theme_stylebox_override("normal", box)
	stamp.show()
	# Slams down onto the card like an ink stamp.
	stamp.pivot_offset = stamp.size / 2.0
	stamp.scale = Vector2.ONE * 2.2
	stamp.modulate.a = 0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(stamp, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(stamp, "modulate:a", 1.0, 0.12)
	if won:
		lights_interval = 0.12


func _on_money_changed(amount: int) -> void:
	balance_label.text = "$%d" % amount
	balance_label.pivot_offset = balance_label.size / 2.0
	var tween := create_tween()
	tween.tween_property(balance_label, "scale", Vector2.ONE * 1.25, 0.08)
	tween.tween_property(balance_label, "scale", Vector2.ONE, 0.15)


## One symbol's picture out of the shared sheet.
static func icon_for(frame: int) -> Texture2D:
	var atlas := AtlasTexture.new()
	atlas.atlas = SHEET
	var cell := SHEET.get_size() / Vector2(SHEET_FRAMES, 1)
	atlas.region = Rect2(Vector2(cell.x * frame, 0), cell)
	return atlas


## Camera zoom/position that fits `bounds` (card-local px, card at `origin`)
## into WINDOW_RECT, leaving `margin` px around it for the rolling coin.
static func fit_camera(camera: Camera2D, origin: Vector2, bounds: Rect2, margin: float) -> void:
	var grown := bounds.grow(margin)
	var zoom := minf(WINDOW_RECT.size.x / grown.size.x, WINDOW_RECT.size.y / grown.size.y)
	var view_center := camera.get_viewport_rect().size / 2.0
	camera.zoom = Vector2.ONE * zoom
	camera.anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	camera.position = origin + grown.get_center() - (WINDOW_RECT.get_center() - view_center) / zoom
	camera.reset_smoothing()
