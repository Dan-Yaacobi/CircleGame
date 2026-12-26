extends Node

signal money_changed(new_amount: int)

const STARTING_MONEY: int = 20
const SHOP_SCENE: String = "res://Scenes/Shop/shop.tscn"
const COIN_SELECT_SCENE: String = "res://Scenes/start_menu.tscn"
const ABILITY_SHOP_SCENE: String = "res://Scenes/Shop/ability_shop.tscn"
const ABILITY_SCRATCH_SCENE: String = "res://Scenes/ability_scratch.tscn"
const BONUS_SCENE: String = "res://Scenes/bonus_card.tscn"
const DEFAULT_COIN: CoinType = preload("res://Resources/Coins/penny.tres")
const CARD_GENERATOR: CardGenerator = preload("res://Resources/card_generator.tres")
const RUN_RULES: RunRules = preload("res://Resources/run_rules.tres")

var money: int = STARTING_MONEY:
	set(value):
		money = value
		money_changed.emit(money)

# Chosen on the coin select screen; applied to the Player in each level.
var current_coin: CoinType = DEFAULT_COIN

# The card the player just bought — set by the shop, read by the level to
# know which level to generate. Null when a level is run directly from the
# editor, so levels still work standalone (they just don't pay).
var current_card: CardType
var current_shape: ShapeType  # the shape it was rolled in

# Kept between runs, and saved: gold cashed out of runs, and the coins it
# unlocked (CoinType.id). Nothing else carries over.
var gold: int = 0
var unlocked_coins: Array[StringName] = []

var run := RunState.new(RUN_RULES)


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
	get_tree().node_added.connect(_add_button_feedback)
	_load()


func _smooth_text(node: Node) -> void:
	if (node is Label or node is Button or node is RichTextLabel or node is LineEdit) \
			and node.texture_filter == CanvasItem.TEXTURE_FILTER_PARENT_NODE:
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _add_button_feedback(node: Node) -> void:
	if node is BaseButton:
		ButtonFx.add_feedback(node)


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
		gold = cfg.get_value("progress", "gold", cfg.get_value("progress", "bank", 0))  # "bank" in older saves
		unlocked_coins.assign(cfg.get_value("progress", "coins", []))


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)  # keep any other keys
	cfg.set_value("progress", "tutorial_done", tutorial_done)
	cfg.set_value("settings", "aim_mode", aim_mode)
	cfg.set_value("progress", "gold", gold)
	cfg.set_value("progress", "coins", unlocked_coins)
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


func buy_card(card: CardType, shape: ShapeType) -> bool:
	if not spend(run.card_price(card)):
		return false
	current_card = card
	current_shape = shape
	return true


# --- Runs ------------------------------------------------------------------

func start_run() -> void:
	reset_money()
	run.start(current_coin)


## The gold that cashing out of the run now would give. The starting money doesn't
## count, or quitting right away would be free money.
func run_profit() -> int:
	return maxi(money - STARTING_MONEY, 0)


func cash_out_run() -> void:
	gold += run_profit()
	run.active = false
	_save()


func buy_ability(ability: AbilityType) -> bool:
	if not run.can_buy_ability(ability, money) or not spend(run.ability_price(ability)):
		return false
	run.claim(ability)
	return true


# --- Coins -------------------------------------------------------------------

func is_unlocked(coin: CoinType) -> bool:
	return coin.unlock_price <= 0 or coin.id in unlocked_coins


func unlock_coin(coin: CoinType) -> bool:
	if is_unlocked(coin) or gold < coin.unlock_price:
		return false
	gold -= coin.unlock_price
	unlocked_coins.append(coin.id)
	_save()
	return true


func current_luck() -> float:
	return current_coin.luck if current_coin else 0.0
