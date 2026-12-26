extends Control

## Phase 1 of a round: the scratch-card stand. Offers each difficulty in a
## random shape; buying one loads its level. The player can also cash out of the run here, and the run
## ends here when they can't afford any card.

const SHOP_CARD = preload("res://Scenes/Shop/shop_card.tscn")

## Every difficulty the stand offers.
@export var cards: Array[CardType] = []

@onready var card_row: GridContainer = $Center/VBox/CardRow
@onready var round_label: Label = $RoundLabel
@onready var ability_list: AbilityList = $AbilityList
@onready var cash_out_button: Button = $CashOutButton
@onready var how_to_play_button: Button = $HowToPlayButton
@onready var end_panel: Control = $EndPanel
@onready var end_message: Label = $EndPanel/VBox/Background/Message
@onready var end_button: Button = $EndPanel/VBox/EndButton
@onready var keep_playing_button: Button = $EndPanel/VBox/KeepPlayingButton

var run: RunState


func _ready() -> void:
	run = GlobalVariables.run
	GlobalVariables.current_card = null
	if not run.active:
		GlobalVariables.start_run()  # the stand was opened from the editor
	run.card_pool = cards
	run.roll_cards()
	for i in run.card_offers.size():
		var card := run.card_offers[i]
		var shape := run.shape_offers[i]
		var shop_card: ShopCard = SHOP_CARD.instantiate()
		card_row.add_child(shop_card)
		shop_card.setup(card, shape)
		shop_card.buy_requested.connect(_on_buy_requested.bind(card, shape))
	round_label.text = "Round %d" % run.round_number
	ability_list.show_abilities(run.abilities, ability_list.size)
	cash_out_button.pressed.connect(_ask_to_cash_out)
	how_to_play_button.pressed.connect(func() -> void: get_tree().change_scene_to_file(GlobalVariables.TUTORIAL_SCENE))
	keep_playing_button.pressed.connect(end_panel.hide)
	end_button.pressed.connect(_end_run)
	end_panel.hide()
	if GlobalVariables.money < run.cheapest_card_price():
		_show_broke()


func _on_buy_requested(card: CardType, shape: ShapeType) -> void:
	if not end_panel.visible and GlobalVariables.buy_card(card, shape):
		get_tree().change_scene_to_file(card.level_scene)


func _ask_to_cash_out() -> void:
	var profit := GlobalVariables.run_profit()
	end_message.text = "End the run\nfor %d gold?" % profit
	if profit == 0:
		end_message.text = "End the run?\nOnly money above $%d\nturns into gold." % GlobalVariables.STARTING_MONEY
	end_button.text = "Cash Out"
	keep_playing_button.show()
	end_panel.show()


# Going broke gives no gold.
func _show_broke() -> void:
	end_message.text = "Out of money!"
	end_button.text = "New Run"
	keep_playing_button.hide()
	cash_out_button.hide()
	how_to_play_button.hide()
	ability_list.hide()
	end_panel.show()
	ButtonFx.attract(end_button)


func _end_run() -> void:
	if keep_playing_button.visible:
		GlobalVariables.cash_out_run()
	run.active = false
	get_tree().change_scene_to_file(GlobalVariables.COIN_SELECT_SCENE)
