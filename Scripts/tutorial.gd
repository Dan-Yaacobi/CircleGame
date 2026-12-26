extends Node

## Walks a first-time player through one practice card. Lives as a child of
## the tutorial level's ScratchCircle; each step waits for the player to
## actually do the thing before moving on.

enum Step { FLICK, REVERSE, CHARGE, GOAL, DONE }

## Free card used for the first run, so it pays like a real card. Replays
## are practice only (no payout).
const TUTORIAL_CARD: CardType = preload("res://Resources/Cards/tutorial.tres")

@onready var panel: Control = $UI/Panel
@onready var step_label: Label = $UI/Panel/VBox/StepLabel
@onready var text_label: Label = $UI/Panel/VBox/Text
@onready var skip_button: Button = $UI/SkipButton

var level: ScratchCircle
var player: Player
var step: Step = Step.FLICK
var pays_reward: bool = false
var _judging_flick: bool = false


func _enter_tree() -> void:
	# Must be set before the level reads it in its _ready.
	pays_reward = not GlobalVariables.tutorial_done
	if pays_reward:
		GlobalVariables.current_card = TUTORIAL_CARD
	else:
		GlobalVariables.current_card = null


func _ready() -> void:
	level = get_parent() as ScratchCircle
	await level.ready  # children are ready before the parent; wait for its wiring
	player = level.player

	player.launched.connect(_on_launched)
	player.reversed.connect(_on_reversed)
	player.landed.connect(_on_landed)
	for node in level.prizes.get_children():
		if node is Prize:
			node.prize_revealed.connect(func(_bad, _id): _refresh_goal.call_deferred())

	_fit_to_card()
	level.next_level_button.text = "Continue"
	skip_button.pressed.connect(_finish)
	_show_step()


# Prints the tutorial onto the card: its text takes the how-to-play panel's
# place, and Skip covers the cash out ticket until the last step.
func _fit_to_card() -> void:
	var frame := level.card_frame
	frame.set_rules_visible(false)
	frame.cash_out_button.hide()
	var rules_rect := Rect2(frame.rules.position, frame.rules.size)
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.position = rules_rect.position
	panel.size = rules_rect.size
	panel.custom_minimum_size = rules_rect.size
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var ink := Color(0.3, 0.22, 0.14)
	step_label.add_theme_color_override("font_color", Color(0.55, 0.05, 0.08))
	step_label.add_theme_font_size_override("font_size", 48)
	text_label.add_theme_color_override("font_color", ink)
	text_label.add_theme_constant_override("outline_size", 0)
	text_label.add_theme_font_size_override("font_size", 46)
	text_label.add_theme_constant_override("line_spacing", -8)
	var ticket := frame.next_button
	skip_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	skip_button.position = ticket.position
	skip_button.size = ticket.size
	for state in ["normal", "hover", "pressed"]:
		skip_button.add_theme_stylebox_override(state, ticket.get_theme_stylebox(state))
		skip_button.add_theme_color_override("font_%s_color" % state if state != "normal" else "font_color", ticket.get_theme_color("font_color"))
	skip_button.add_theme_font_size_override("font_size", 60)


func _process(_delta: float) -> void:
	if step != Step.DONE and level and level.ended:
		_enter(Step.DONE)


func _on_launched(charged: bool) -> void:
	match step:
		Step.FLICK:
			_enter(Step.REVERSE)
		Step.REVERSE:
			_judging_flick = true  # only flicks made during this step count
		Step.CHARGE:
			if charged:
				_enter(Step.GOAL)


func _on_reversed() -> void:
	pass  # success is judged on landing, not on the click itself


# The reverse only counts once the coin actually lands back on the rim it
# was flicked from — clicking twice (back, then forward again) or not at all
# gets a hint instead.
func _on_landed(came_back: bool) -> void:
	if step != Step.REVERSE or not _judging_flick:
		return
	_judging_flick = false
	if came_back:
		_enter(Step.CHARGE)
	else:
		text_label.text = "Not quite - it has to land back where it started.\n\nFlick, then click ONCE while it's still sliding."
		_pop()


func _enter(new_step: Step) -> void:
	step = new_step
	if step == Step.DONE:
		GlobalVariables.mark_tutorial_done()
		skip_button.hide()
		_name_exit_button()
	_show_step()
	if step == Step.GOAL:
		skip_button.hide()
		if not level.ended:
			level.card_frame.cash_out_button.show()


# The level writes its own text on the button when it shows the result.
func _name_exit_button() -> void:
	while not level.next_level_button.visible:
		await get_tree().process_frame
	level.card_frame.stamp.hide()  # it would land on top of the closing text
	if pays_reward and level.payout > 0:
		level.next_level_button.text = "+$%d  Continue" % level.payout
	else:
		level.next_level_button.text = "Continue"


func _show_step() -> void:
	step_label.text = "Tutorial  %d / %d" % [mini(step + 1, Step.DONE), Step.DONE]
	match step:
		Step.FLICK:
			text_label.text = "Your coin rolls around the edge of the card.\n\nClick (or press Space) to flick it across!"
		Step.REVERSE:
			text_label.text = "Flick again, and click WHILE it's sliding to bring it back to where it started."
		Step.CHARGE:
			if GlobalVariables.aim_mode:
				text_label.text = "Hold the button to aim - move the mouse to steer the line, then release to flick that way.\n\nUse it to line up your shots."
			else:
				text_label.text = "Hold the button to roll faster, then release to flick.\n\nUse it to line up your shots."
		Step.GOAL:
			_refresh_goal()
			return
		Step.DONE:
			step_label.text = "Tutorial complete!"
			text_label.text = "Buy cards at the stand. Better cards hold more money and more skulls."
	_pop()


# The last step teaches the pot, and tracks what's in it.
func _refresh_goal() -> void:
	if step != Step.GOAL or level.ended:
		return
	var lines := PackedStringArray()
	if level.pot.value == 0:
		lines.append("Scratch off the cherries: each one adds money to your pot!")
	else:
		lines.append("$%d in the pot! Three of a kind doubles it." % level.pot.value)
	lines.append("\n3 skulls and you lose it all. Cash out any time to keep what you have.")
	text_label.text = "\n".join(lines)
	_pop()


func _pop() -> void:
	panel.pivot_offset = panel.size / 2.0
	panel.scale = Vector2.ONE * 0.92
	create_tween().tween_property(panel, "scale", Vector2.ONE, 0.18) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _finish() -> void:
	GlobalVariables.mark_tutorial_done()
	get_tree().change_scene_to_file(GlobalVariables.SHOP_SCENE)
