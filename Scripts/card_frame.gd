class_name CardFrame extends Node

## The full-screen scratch card the level is played on (portrait 1080x1920).
## The card art sits behind the play field; the gray scratch area is fitted
## into WINDOW_RECT in the bottom half. The HUD is part of the card itself:
## title ribbon, the "win up to" plaque, the how-to-play slots that fill as
## you find prizes, and the balance printed in the footer.
##
## Art is made by Tools/card_art/gen_card_art.py — its layout constants
## (art px) are these rects / 4.

## The play field's on-screen area: the inside of the cream window.
const WINDOW_RECT := Rect2(96, 920, 888, 832)

const SOCKET_PRIZE: Texture2D = preload("res://Assets/Cards/SocketPrize.png")
const SOCKET_SKULL: Texture2D = preload("res://Assets/Cards/SocketSkull.png")
const LIGHTS_A: Texture2D = preload("res://Assets/Cards/LightsA.png")
const LIGHTS_B: Texture2D = preload("res://Assets/Cards/LightsB.png")
const SOCKET_SIZE := 96.0  # 24 art px at 4x
const GHOST := Color(0.35, 0.27, 0.19, 0.3)  # an unfound prize, printed faintly in its slot

@onready var frame_rect: TextureRect = $Art/Frame
@onready var lights_rect: TextureRect = $Art/Lights
@onready var title_label: Label = $HUD/Root/Title
@onready var plaque_label: Label = $HUD/Root/Plaque
@onready var rules: Control = $HUD/Root/Rules
@onready var match_slots: HBoxContainer = $HUD/Root/Rules/MatchSlots
@onready var avoid_slots: HBoxContainer = $HUD/Root/Rules/AvoidSlots
@onready var match_label: Label = $HUD/Root/Rules/MatchLabel
@onready var avoid_label: Label = $HUD/Root/Rules/AvoidLabel
@onready var balance_label: Label = $HUD/Root/Balance
@onready var stamp: Label = $HUD/Root/Stamp
@onready var next_button: Button = $HUD/Root/NextButton
@onready var restart_button: Button = $HUD/Root/RestartButton

## Seconds between marquee light swaps; faster once the card is won.
@export var lights_interval: float = 0.45
var _lights_time: float = 0.0
var _lights_on_a: bool = true

# id -> the slots for that prize, filled left to right as they're found.
var _slots: Dictionary[int, Array] = {}
var _bad_slots: Array = []


func _ready() -> void:
	stamp.hide()
	next_button.hide()
	restart_button.hide()
	GlobalVariables.money_changed.connect(_on_money_changed)
	balance_label.text = "$%d" % GlobalVariables.money


func _process(delta: float) -> void:
	_lights_time += delta
	if _lights_time >= lights_interval:
		_lights_time = 0.0
		_lights_on_a = not _lights_on_a
		lights_rect.texture = LIGHTS_A if _lights_on_a else LIGHTS_B


## Theme art, title and the prize line on the plaque.
func setup(frame_texture: Texture2D, title: String, plaque: String) -> void:
	if frame_texture:
		frame_rect.texture = frame_texture
	title_label.text = title.to_upper()
	plaque_label.text = plaque


## Builds the slot rows from the level's prizes: one group of `to_win` slots
## per good symbol, and `to_lose` skull slots. Each slot shows its symbol
## faintly until found.
func build_slots(prizes: Array, to_win: int, to_lose: int) -> void:
	for child in match_slots.get_children() + avoid_slots.get_children():
		child.queue_free()
	_slots.clear()
	_bad_slots.clear()
	var good_icons: Dictionary[int, Texture2D] = {}
	var bad_icon: Texture2D = null
	for prize in prizes:
		if not prize is Prize:
			continue
		var icon := _icon_of(prize)
		if prize.bad:
			if not bad_icon:
				bad_icon = icon
		elif not good_icons.has(prize.frame):
			good_icons[prize.frame] = icon
	var ids := good_icons.keys()
	ids.sort()
	for i in ids.size():
		if i > 0:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(20, 0)
			match_slots.add_child(gap)
		var group: Array = []
		for n in to_win:
			group.append(_make_slot(match_slots, SOCKET_PRIZE, good_icons[ids[i]]))
		_slots[ids[i]] = group
	for n in to_lose:
		_bad_slots.append(_make_slot(avoid_slots, SOCKET_SKULL, bad_icon))
	match_label.text = "MATCH %d\nTO WIN" % to_win
	avoid_label.text = "%d SKULLS\nLOSE" % to_lose
	# Many slots (e.g. 6 skulls): shrink the row to keep it on the panel.
	for row in [match_slots, avoid_slots]:
		_fit_row(row)


func _fit_row(row: HBoxContainer) -> void:
	var width := 0.0
	for child in row.get_children():
		width += (child as Control).custom_minimum_size.x
	width += row.get_theme_constant("separation") * maxi(row.get_child_count() - 1, 0)
	var room: float = row.size.x
	row.pivot_offset = row.size / 2.0  # the row is centered: shrink toward its middle
	row.scale = Vector2.ONE * minf(1.0, room / maxf(width, 1.0))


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
	slot.set_meta("filled", false)
	return slot


## A prize was scratched off: drop it into its next empty slot.
func add_found(id: int, bad: bool) -> void:
	var slot := reserve_slot(id, bad)
	if slot:
		fill_slot(slot)


## Claims the next free slot for a found prize (null if its row is full),
## so a prize can fly to it before it's filled in.
func reserve_slot(id: int, bad: bool) -> TextureRect:
	var group: Array = _bad_slots if bad else _slots.get(id, [])
	for slot: TextureRect in group:
		if slot.get_meta("reserved", false):
			continue
		slot.set_meta("reserved", true)
		return slot
	return null


func fill_slot(slot: TextureRect) -> void:
	slot.set_meta("filled", true)
	var art := slot.get_node_or_null("Icon") as TextureRect
	if art:
		art.modulate = Color.WHITE
	slot.pivot_offset = slot.size / 2.0
	slot.scale = Vector2.ONE * 1.45
	create_tween().set_ignore_time_scale().tween_property(slot, "scale", Vector2.ONE, 0.3) \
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


## Swaps the plaque text, e.g. "FIND THE $!" once three match.
func set_plaque(text: String, color: Color = Color(0.23, 0.13, 0.03)) -> void:
	plaque_label.text = text
	plaque_label.add_theme_color_override("font_color", color)
	plaque_label.pivot_offset = plaque_label.size / 2.0
	plaque_label.scale = Vector2.ONE * 1.2
	create_tween().tween_property(plaque_label, "scale", Vector2.ONE, 0.2) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_rules_visible(on: bool) -> void:
	rules.visible = on


## Stamps the card WINNER / NO LUCK and turns the plaque into the button.
func show_result(won: bool) -> void:
	stamp.text = "WINNER!" if won else "NO LUCK"
	var ink := Color(0.1, 0.55, 0.2) if won else Color(0.75, 0.1, 0.12)
	stamp.add_theme_color_override("font_color", ink)
	var box := stamp.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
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
	plaque_label.hide()
	if won:
		lights_interval = 0.12


func _on_money_changed(amount: int) -> void:
	balance_label.text = "$%d" % amount
	balance_label.pivot_offset = balance_label.size / 2.0
	var tween := create_tween()
	tween.tween_property(balance_label, "scale", Vector2.ONE * 1.25, 0.08)
	tween.tween_property(balance_label, "scale", Vector2.ONE, 0.15)


static func _icon_of(prize: Prize) -> Texture2D:
	var sprite := prize.get_node_or_null("Sprite2D") as Sprite2D
	if not sprite or not sprite.texture:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = sprite.texture
	var cell := sprite.texture.get_size() / Vector2(sprite.hframes, sprite.vframes)
	var col := prize.frame % sprite.hframes
	var row := prize.frame / sprite.hframes
	atlas.region = Rect2(Vector2(col, row) * cell, cell)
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
