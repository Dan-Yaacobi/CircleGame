@tool
class_name BonusCard extends ScratchCircle

## The free card offered instead of an ability after a card without a skull.
## It has no skulls either, but a short timer: whatever is in the pot when it
## runs out is paid. Sometimes there is nothing under the foil at all.
## Tuned in Resources/run_rules.tres.

const FOIL := Color(1.0, 0.8, 0.25)
const FOIL_TINT := 0.85
const FOIL_PATTERN := 2  # rings

var _time_left: float = 0.0
var _started: bool = false  # the clock waits for the first flick


func _ready() -> void:
	if not Engine.is_editor_hint():
		if not GlobalVariables.run.active:
			GlobalVariables.start_run()  # opened from the editor
		GlobalVariables.current_card = null
		_time_left = GlobalVariables.RUN_RULES.bonus_time
		counts_for_streak = false
	super()
	if not Engine.is_editor_hint():
		_tint_foil(FOIL, FOIL_TINT, FOIL_PATTERN)
		player.launched.connect(func(_charged: bool) -> void: _started = true)


func _process(delta: float) -> void:
	super(delta)
	if Engine.is_editor_hint() or not _started or ended:
		return
	_time_left = maxf(_time_left - delta, 0.0)
	card_frame.set_time_left(_time_left)
	if _time_left <= 0.0:
		_finish(Outcome.TIME_UP)


func _uses_abilities() -> bool:
	return true


func _pays() -> bool:
	return true


func _content_level() -> int:
	return GlobalVariables.run.bonus_level()


func _roll_items(level: int, rng: RandomNumberGenerator) -> Array[CardGenerator.Item]:
	if rng.randf() < GlobalVariables.RUN_RULES.bonus_empty_chance:
		return []
	return super(level, rng).filter(func(item: CardGenerator.Item) -> bool: return not item.is_skull())


func _setup_card_frame() -> void:
	# Here and not in _ready: the abilities read the coin's size right after.
	player.boost(GlobalVariables.RUN_RULES.bonus_coin_size, 1.0)
	super()
	card_frame.show_as_bonus(_time_left)


func _on_next_level_button_pressed() -> void:
	GlobalVariables.run.next_round()
	get_tree().change_scene_to_file(GlobalVariables.SHOP_SCENE)
