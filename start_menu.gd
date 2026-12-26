extends Control

## Coin select: flip through the coins, see their stats, pick one or unlock
## it with gold.

@export var coins: Array[CoinType] = []

const GOLD_ICON: Texture2D = preload("res://Assets/Menu/MoneyCoin.png")

# Stat ranges the bars are drawn against (min..max → empty..full).
const SPEED_RANGE := Vector2(0.5, 1.5)
const SIZE_RANGE := Vector2(2.0, 6.0)
const LUCK_RANGE := Vector2(0.0, 4.0)

@onready var coin_rect: TextureRect = $Center/VBox/Picker/Coin
@onready var name_label: Label = $Center/VBox/Name
@onready var speed_bar: ProgressBar = $Center/VBox/Stats/SpeedBar
@onready var size_bar: ProgressBar = $Center/VBox/Stats/SizeBar
@onready var luck_bar: ProgressBar = $Center/VBox/Stats/LuckBar
@onready var prev_button: Button = $Center/VBox/Picker/PrevButton
@onready var next_button: Button = $Center/VBox/Picker/NextButton
@onready var choose_button: Button = $Center/VBox/ChooseButton
@onready var aim_toggle: CheckButton = $Center/VBox/AimToggle
@onready var gold_label: Label = $Gold/Amount

var index: int = 0


func _ready() -> void:
	index = maxi(coins.find(GlobalVariables.current_coin), 0)
	prev_button.pressed.connect(_step.bind(-1))
	next_button.pressed.connect(_step.bind(1))
	choose_button.pressed.connect(_on_choose_button_pressed)
	aim_toggle.button_pressed = GlobalVariables.aim_mode
	aim_toggle.toggled.connect(GlobalVariables.set_aim_mode)
	_show_coin(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left"):
		_step(-1)
	elif event.is_action_pressed("ui_right"):
		_step(1)


func _process(delta: float) -> void:
	# Gentle idle bob so the coin feels alive.
	coin_rect.pivot_offset = coin_rect.size / 2.0
	coin_rect.rotation = sin(Time.get_ticks_msec() / 400.0) * 0.08


func _step(dir: int) -> void:
	if coins.is_empty():
		return
	index = wrapi(index + dir, 0, coins.size())
	_show_coin(true)


func _show_coin(animate: bool) -> void:
	if coins.is_empty():
		return
	var coin := coins[index]
	coin_rect.texture = coin.texture
	name_label.text = coin.display_name
	_show_price()
	_set_bar(speed_bar, coin.speed, SPEED_RANGE, animate)
	_set_bar(size_bar, coin.size, SIZE_RANGE, animate)
	_set_bar(luck_bar, coin.luck, LUCK_RANGE, animate)
	if animate:
		coin_rect.scale = Vector2.ONE * 0.75
		create_tween().tween_property(coin_rect, "scale", Vector2.ONE, 0.2) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# A locked coin is a dark silhouette, and the button asks for its price.
func _show_price() -> void:
	var coin := coins[index]
	var locked := not GlobalVariables.is_unlocked(coin)
	gold_label.text = str(GlobalVariables.gold)
	coin_rect.self_modulate = Color(0.12, 0.1, 0.16) if locked else Color.WHITE
	choose_button.icon = GOLD_ICON if locked else null
	choose_button.text = "%d" % coin.unlock_price if locked else "Play"
	choose_button.disabled = locked and GlobalVariables.gold < coin.unlock_price


func _set_bar(bar: ProgressBar, value: float, range_: Vector2, animate: bool) -> void:
	var target := clampf(inverse_lerp(range_.x, range_.y, value), 0.0, 1.0) * 100.0
	target = maxf(target, 4.0)  # always show a sliver
	if animate:
		create_tween().tween_property(bar, "value", target, 0.2).set_ease(Tween.EASE_OUT)
	else:
		bar.value = target


func _on_choose_button_pressed() -> void:
	if not coins.is_empty():
		if not GlobalVariables.is_unlocked(coins[index]):
			if GlobalVariables.unlock_coin(coins[index]):
				_show_coin(true)
			return
		GlobalVariables.current_coin = coins[index]
	GlobalVariables.start_run()
	# First time playing → walk through the tutorial card before the shop.
	var next := GlobalVariables.SHOP_SCENE if GlobalVariables.tutorial_done else GlobalVariables.TUTORIAL_SCENE
	get_tree().change_scene_to_file(next)
