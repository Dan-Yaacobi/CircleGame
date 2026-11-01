class_name ShopCard extends PanelContainer

## One card on display at the stand. The whole card is the button: hover
## and the ticket pops out, click to buy. The price button works too.

signal buy_requested(card: CardType)

@onready var name_label: Label = $VBox/Name
@onready var icon_rect: TextureRect = $VBox/Icon
@onready var description_label: Label = $VBox/Description
@onready var prize_label: Label = $VBox/Prize
@onready var buy_button: Button = $VBox/BuyButton

var card: CardType
var _hovered: bool = false
var _hover_tween: Tween
var _panel_style: StyleBoxFlat
var _base_border: Color


func setup(_card: CardType) -> void:
	card = _card
	name_label.text = card.display_name
	name_label.add_theme_color_override("font_color", card.color)
	icon_rect.texture = card.icon
	description_label.text = card.description
	prize_label.text = "Win $%d - $%d" % [card.prize_min, card.prize_max]
	buy_button.text = "Buy  $%d" % card.price
	refresh()


func _ready() -> void:
	# Own copy of the panel style so hovering one card doesn't light up all three.
	_panel_style = (get_theme_stylebox("panel") as StyleBoxFlat).duplicate()
	add_theme_stylebox_override("panel", _panel_style)
	_base_border = _panel_style.border_color
	buy_button.pressed.connect(_buy)
	GlobalVariables.money_changed.connect(func(_m): refresh())
	gui_input.connect(_on_gui_input)


func _process(_delta: float) -> void:
	# Polled instead of mouse_entered/exited so moving between the card's
	# children never flickers the hover off.
	var hovered := _affordable() and get_global_rect().has_point(get_global_mouse_position())
	if hovered != _hovered:
		_hovered = hovered
		_animate_hover()


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_buy()
		accept_event()


func _buy() -> void:
	if card and _affordable():
		buy_requested.emit(card)


func _affordable() -> bool:
	return card != null and GlobalVariables.can_afford(card.price)


func refresh() -> void:
	if not card:
		return
	var affordable := _affordable()
	buy_button.disabled = not affordable
	modulate = Color.WHITE if affordable else Color(0.6, 0.6, 0.6)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if affordable else Control.CURSOR_ARROW


func _animate_hover() -> void:
	if _hover_tween:
		_hover_tween.kill()
	icon_rect.pivot_offset = icon_rect.size / 2.0
	pivot_offset = size / 2.0
	_hover_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _hovered:
		_hover_tween.tween_property(icon_rect, "scale", Vector2.ONE * 1.15, 0.18)
		_hover_tween.tween_property(icon_rect, "rotation", deg_to_rad(-4.0), 0.18)
		_hover_tween.tween_property(self, "scale", Vector2.ONE * 1.04, 0.18)
		_panel_style.border_color = Color(1, 0.95, 0.6)
		_panel_style.set_border_width_all(5)
	else:
		_hover_tween.tween_property(icon_rect, "scale", Vector2.ONE, 0.15)
		_hover_tween.tween_property(icon_rect, "rotation", 0.0, 0.15)
		_hover_tween.tween_property(self, "scale", Vector2.ONE, 0.15)
		_panel_style.border_color = _base_border
		_panel_style.set_border_width_all(3)
