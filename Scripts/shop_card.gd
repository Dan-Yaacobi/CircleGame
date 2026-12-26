class_name ShopCard extends PanelContainer

## One card or ability ticket on display at the stand. The whole card is the button: hover
## and the ticket pops out, click to buy. The price button works too.

signal buy_requested

const ICON_SHINE: Shader = preload("res://Shaders/icon_shine.gdshader")
const SHINE_STAGGER := 0.45  # seconds between neighboring tickets' glints

@onready var name_label: Label = $VBox/Name
@onready var icon_rect: TextureRect = $VBox/Icon
@onready var description_label: Label = $VBox/Description
@onready var prize_label: Label = $VBox/Prize
@onready var buy_button: Button = $VBox/BuyButton

var price: int = -1  # -1 until set up
var reserve: int = 0  # money that has to be left after buying
var _hovered: bool = false
var _hover_tween: Tween
var _panel_style: PixelBox
var _base_border: Color


func setup(card: CardType, shape: ShapeType) -> void:
	var run := GlobalVariables.run
	var level := run.card_level(card)
	name_label.text = card.display_name
	name_label.add_theme_color_override("font_color", card.color)
	icon_rect.texture = card.icons.get(shape.id)
	var generator := GlobalVariables.CARD_GENERATOR
	var worth := generator.estimate_worth(level, GlobalVariables.current_luck())
	var fewest := generator.min_prizes(level)
	description_label.text = "%s\n%d-%d prizes\n%d skulls" % [shape.display_name, fewest, fewest + generator.extra_prizes, generator.skull_count(level)]
	prize_label.text = "Holds $%d - $%d" % [worth.x, worth.y]
	_set_price(run.card_price(card))


## An ability ticket: says everything but which ability it is.
func setup_ability(ability: AbilityType, icon: Texture2D) -> void:
	name_label.text = AbilityType.STAT_NAMES[ability.stat]
	name_label.add_theme_color_override("font_color", ability.color())
	icon_rect.texture = icon
	_shine(ability.stat * SHINE_STAGGER)
	description_label.text = AbilityType.RARITY_NAMES[ability.rarity]
	description_label.add_theme_font_size_override("font_size", 34)
	description_label.add_theme_color_override("font_color", AbilityType.RARITY_COLORS[ability.rarity])
	prize_label.hide()
	# In its stat's color, unlike the dark, gold-framed scratch cards.
	_base_border = ability.color()
	_panel_style.border_color = _base_border
	_panel_style.bg_color = Color(ability.color().darkened(0.72), 0.94)
	_panel_style.corner = 7
	reserve = GlobalVariables.run.cheapest_card_price(1)
	_set_price(GlobalVariables.run.ability_price(ability))


func _shine(delay: float) -> void:
	var shine := ShaderMaterial.new()
	shine.shader = ICON_SHINE
	shine.set_shader_parameter("phase", -delay)
	icon_rect.material = shine


func _set_price(amount: int) -> void:
	price = amount
	buy_button.text = "$%d" % price
	refresh()


func _ready() -> void:
	# Own copy of the panel style so hovering one card doesn't light up all three.
	_panel_style = (get_theme_stylebox("panel") as PixelBox).duplicate()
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
	if _affordable():
		buy_requested.emit()


func _affordable() -> bool:
	return price >= 0 and GlobalVariables.can_afford(price + reserve)


func refresh() -> void:
	if price < 0:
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
		_panel_style.border = 2
	else:
		_hover_tween.tween_property(icon_rect, "scale", Vector2.ONE, 0.15)
		_hover_tween.tween_property(icon_rect, "rotation", 0.0, 0.15)
		_hover_tween.tween_property(self, "scale", Vector2.ONE, 0.15)
		_panel_style.border_color = _base_border
		_panel_style.border = 1
