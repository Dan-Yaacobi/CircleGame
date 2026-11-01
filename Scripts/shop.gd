extends Control

## The scratch-card stand: shows the cards on offer and the player's money.
## Buying a card spends the money and loads that card's level.

const SHOP_CARD = preload("res://Scenes/Shop/shop_card.tscn")

@export var cards: Array[CardType] = []

@onready var card_row: HBoxContainer = $Center/VBox/CardRow
@onready var broke_panel: Control = $BrokePanel
@onready var start_over_button: Button = $BrokePanel/VBox/StartOverButton
@onready var change_coin_button: Button = $ChangeCoinButton
@onready var how_to_play_button: Button = $HowToPlayButton


func _ready() -> void:
	GlobalVariables.current_card = null
	for card in cards:
		var shop_card: ShopCard = SHOP_CARD.instantiate()
		card_row.add_child(shop_card)
		shop_card.setup(card)
		shop_card.buy_requested.connect(_on_buy_requested)
	start_over_button.text = "Start Over ($%d)" % GlobalVariables.STARTING_MONEY
	start_over_button.pressed.connect(_on_start_over_pressed)
	change_coin_button.pressed.connect(func(): get_tree().change_scene_to_file(GlobalVariables.COIN_SELECT_SCENE))
	how_to_play_button.pressed.connect(func(): get_tree().change_scene_to_file(GlobalVariables.TUTORIAL_SCENE))
	GlobalVariables.money_changed.connect(func(_m): _update_broke())
	_update_broke()


func _on_buy_requested(card: CardType) -> void:
	if not GlobalVariables.buy_card(card):
		return
	get_tree().change_scene_to_file(card.level_scene)


# Out of money and can't buy even the cheapest card → offer a fresh start.
func _update_broke() -> void:
	var cheapest := INF
	for card in cards:
		cheapest = min(cheapest, card.price)
	broke_panel.visible = not cards.is_empty() and GlobalVariables.money < cheapest


func _on_start_over_pressed() -> void:
	GlobalVariables.reset_money()
