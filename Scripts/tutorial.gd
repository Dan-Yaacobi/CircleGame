extends Node

## Walks a first-time player through one practice card. Lives as a child of
## the tutorial level's ScratchCircle; each step waits for the player to
## actually do the thing before moving on.

enum Step { FLICK, REVERSE, CHARGE, GOAL, DONE }

## Free card used for the first run, so the $ badge shows and pays its
## prize like a real card. Replays are practice only (no payout).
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
	# Must be set before the level's children (e.g. the $ badge) read it in
	# their _ready.
	pays_reward = not GlobalVariables.tutorial_done
	if pays_reward:
		GlobalVariables.current_card = TUTORIAL_CARD
		GlobalVariables.current_prize = TUTORIAL_CARD.roll_prize()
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
		elif node is PrizeAmount:
			node.amount_revealed.connect(func(_amount): _refresh_goal.call_deferred())

	_fit_to_card()
	level.next_level_button.text = "Go to the Stand"
	skip_button.pressed.connect(_finish)
	_show_step()


# Prints the tutorial onto the card: its text takes the how-to-play panel's
# place, and Skip becomes the ticket on the prize plaque (where the claim
# button appears at the end).
func _fit_to_card() -> void:
	var frame := level.card_frame
	frame.set_rules_visible(false)
	frame.plaque_label.hide()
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
		if pays_reward:
			level.next_level_button.text = "+$%d  Go to the Stand" % GlobalVariables.current_prize
		else:
			level.next_level_button.text = "Go to the Stand"
	_show_step()


func _show_step() -> void:
	step_label.text = "Tutorial  %d / %d" % [mini(step + 1, Step.DONE), Step.DONE]
	match step:
		Step.FLICK:
			text_label.text = "Your coin rolls around the edge of the card.\n\nClick (or press Space) to flick it across!"
		Step.REVERSE:
			text_label.text = "Nice! The coin scratches everything it slides over.\n\nFlick again, and click WHILE it's sliding to bring it back to where it started."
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
			text_label.text = "Buy cards at the stand. Harder cards pay more, and luckier coins roll bigger prizes."
			if pays_reward:
				text_label.text = "You won $%d!\n\n" % GlobalVariables.current_prize + text_label.text
			else:
				text_label.text += "\n\n(Practice run - the reward only pays once.)"
	_pop()


# The last step's text tracks progress: 3 matching symbols + the $ badge.
func _refresh_goal() -> void:
	if step != Step.GOAL:
		return
	var best := 0
	for count in level.prize_found.values():
		best = maxi(best, count)
	var badge_found := level.prize_amount_node == null or level.prize_amount_node.revealed
	var lines := PackedStringArray()
	lines.append("Win the card:\n- 3 matching symbols (%d/3)" % mini(best, 3))
	lines.append("- the $ badge %s" % ("(found!)" if badge_found else "(your prize)"))
	lines.append("\nAvoid skulls: 3 and you lose the card.")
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
