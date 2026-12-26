extends Control

## Phase 2 of a round: three ability tickets, one per stat. Buy one to
## scratch it, or skip to the next round. After a card without a single skull,
## a free bonus card can be played instead.

const SHOP_CARD = preload("res://Scenes/Shop/shop_card.tscn")
const ICONS: Array[Texture2D] = [  # by AbilityType.Stat
	preload("res://Assets/Menu/AbilityLuck.png"),
	preload("res://Assets/Menu/AbilitySize.png"),
	preload("res://Assets/Menu/AbilitySpeed.png"),
]

@onready var card_row: GridContainer = $Center/VBox/CardRow
@onready var round_label: Label = $RoundLabel
@onready var ability_list: AbilityList = $AbilityList
@onready var warning_label: Label = $Warning
@onready var bonus_button: Button = $BonusButton
@onready var skip_button: Button = $SkipButton


func _ready() -> void:
	var run := GlobalVariables.run
	if not run.active:
		GlobalVariables.start_run()  # opened from the editor
	if run.ticket_offers.is_empty():
		run.roll_tickets()
	for ability in run.ticket_offers:
		var ticket: ShopCard = SHOP_CARD.instantiate()
		card_row.add_child(ticket)
		ticket.setup_ability(ability, ICONS[ability.stat])
		ticket.buy_requested.connect(_on_buy_requested.bind(ability))
	round_label.text = "Round %d" % run.round_number
	var list_area := ability_list.size
	if run.bonus_offered:
		list_area.y = bonus_button.position.y - ability_list.position.y - 10.0
	ability_list.show_abilities(run.abilities, list_area)
	warning_label.text = "Keep at least $%d for your next card" % run.cheapest_card_price(1)
	bonus_button.visible = run.bonus_offered
	bonus_button.text = "FREE BONUS CARD\n%d seconds, no skulls. Might be empty!" % roundi(run.rules.bonus_time)
	bonus_button.pressed.connect(_on_bonus_pressed)
	skip_button.pressed.connect(_on_skip_pressed)


func _on_buy_requested(ability: AbilityType) -> void:
	if GlobalVariables.buy_ability(ability):
		get_tree().change_scene_to_file(GlobalVariables.ABILITY_SCRATCH_SCENE)


func _on_bonus_pressed() -> void:
	get_tree().change_scene_to_file(GlobalVariables.BONUS_SCENE)


func _on_skip_pressed() -> void:
	GlobalVariables.run.next_round()
	get_tree().change_scene_to_file(GlobalVariables.SHOP_SCENE)
