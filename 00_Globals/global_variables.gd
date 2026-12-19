extends Node

signal money_changed(new_amount: int)

const STARTING_MONEY: int = 20
const SHOP_SCENE: String = "res://Scenes/Shop/shop.tscn"
const COIN_SELECT_SCENE: String = "res://Scenes/start_menu.tscn"
const DEFAULT_COIN: CoinType = preload("res://Resources/Coins/penny.tres")

var money: int = STARTING_MONEY:
	set(value):
		money = value
		money_changed.emit(money)

# Chosen on the coin select screen; applied to the Player in each level.
var current_coin: CoinType = DEFAULT_COIN

# The card the player just bought — set by the shop, read by the level to
# know how much a win pays out. Null when a level is run directly from the
# editor, so levels still work standalone.
var current_card: CardType
# The hidden prize rolled for current_card at purchase. Revealed by
# scratching the prize badge on the card.
var current_prize: int = 0


const TUTORIAL_SCENE: String = "res://Scenes/Levels/Tutorial.tscn"
const SAVE_PATH: String = "user://save.cfg"

# Persisted across launches so the tutorial only auto-plays the first time.
var tutorial_done: bool = false

# Shot style, toggled on the coin select menu. Off: hold to roll faster,
# release to flick through the center. On: hold to aim with the mouse,
# release to flick along the aim line.
var aim_mode: bool = false


func _ready() -> void:
	# The coin moves in _physics_process (60 Hz). Without interpolation, on
	# a faster display (e.g. 165 Hz) it only moves on ~1 in 3 frames and
	# visibly stutters. Interpolation draws it smoothly between ticks.
	get_tree().physics_interpolation = true
	# The project filters textures as Nearest (for the pixel art), and text
	# would inherit that — so scaled UI text came out blocky. The font is
	# imported as MSDF, which only stays sharp at every scale when sampled
	# with Linear filtering, so switch every text node over as it appears.
	get_tree().node_added.connect(_smooth_text)
	_load()


func _smooth_text(node: Node) -> void:
	if (node is Label or node is Button or node is RichTextLabel or node is LineEdit) \
			and node.texture_filter == CanvasItem.TEXTURE_FILTER_PARENT_NODE:
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func mark_tutorial_done() -> void:
	tutorial_done = true
	_save()


func set_aim_mode(on: bool) -> void:
	aim_mode = on
	_save()


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		tutorial_done = cfg.get_value("progress", "tutorial_done", false)
		aim_mode = cfg.get_value("settings", "aim_mode", false)


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)  # keep any other keys
	cfg.set_value("progress", "tutorial_done", tutorial_done)
	cfg.set_value("settings", "aim_mode", aim_mode)
	cfg.save(SAVE_PATH)


func can_afford(price: int) -> bool:
	return money >= price


# Returns false (and spends nothing) if the player can't afford it.
func spend(amount: int) -> bool:
	if not can_afford(amount):
		return false
	money -= amount
	return true


func add_money(amount: int) -> void:
	money += amount


func reset_money() -> void:
	money = STARTING_MONEY


func buy_card(card: CardType) -> bool:
	if not spend(card.price):
		return false
	current_card = card
	var luck := current_coin.luck if current_coin else 0.0
	current_prize = card.roll_prize(luck)
	return true
