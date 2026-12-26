@tool
class_name AbilityScratch extends ScratchCircle

## Scratching a bought ability ticket: a scratch card with the ability
## written under the foil instead of symbols. Nothing to lose here; once
## enough foil is gone the rest clears by itself.

const FRAMES: Array[Texture2D] = [  # by AbilityType.Stat
	preload("res://Assets/Cards/FrameEasy.png"),
	preload("res://Assets/Cards/FrameMedium.png"),
	preload("res://Assets/Cards/FrameSquare.png"),
]
const UNDERS: Array[Texture2D] = [
	preload("res://Assets/Cards/UnderEasy.png"),
	preload("res://Assets/Cards/UnderMedium.png"),
	preload("res://Assets/Cards/UnderSquare.png"),
]
const FOIL_PATTERNS: Array[int] = [1, 2, 3]  # `pattern` in scratch_cover.gdshader: clovers, rings, chevrons
const INK := Color(0.07, 0.05, 0.09)

## How much of the foil has to go before the rest clears.
@export_range(0.1, 1.0, 0.05) var reveal_at: float = 0.55

## The coin is this much bigger and faster than on a real card, so the
## reveal is quick.
@export_range(1.0, 8.0, 0.1) var coin_size_boost: float = 4.0
@export_range(1.0, 4.0, 0.1) var coin_speed_boost: float = 1.8
## How far the foil goes from silver toward the ability type's color.
@export_range(0.0, 1.0, 0.05) var foil_tint: float = 0.85

var ability: AbilityType
var _text: VBoxContainer


func _ready() -> void:
	if not Engine.is_editor_hint():
		var run := GlobalVariables.run
		if not run.claimed:  # opened from the editor
			if not run.active:
				GlobalVariables.start_run()
			run.claim(run.rules.abilities.pick_random())
		ability = run.claimed
		GlobalVariables.current_card = null
		card_frame_texture = FRAMES[ability.stat]
		background_texture = UNDERS[ability.stat]
		card_title = AbilityType.STAT_NAMES[ability.stat] + " Ability"
	super()
	if not Engine.is_editor_hint():
		_tint_foil(ability.color(), foil_tint, FOIL_PATTERNS[ability.stat])
		player.boost(coin_size_boost, coin_speed_boost)


func _uses_abilities() -> bool:
	return false


func _setup_card_frame() -> void:
	super()
	card_frame.show_as_ability_ticket(ability.color())
	_show_abilities(true)


# What the player has, in the card's panel. Before the reveal it must not give
# the new one away.
func _show_abilities(hide_new: bool) -> void:
	var run := GlobalVariables.run
	var titles: Array[String] = []
	var colors: Array[Color] = []
	for owned in run.abilities:
		var level := run.ability_level(owned)
		if hide_new and owned == ability:
			if run.claimed_new:
				continue
			level -= 1
		titles.append(AbilityList.title(owned, level))
		colors.append(owned.color())
	card_frame.show_ticket_abilities(titles, colors)


# Prints the ability on the card, under the foil.
func _generate_contents() -> void:
	var run := GlobalVariables.run
	_text = VBoxContainer.new()
	_text.alignment = BoxContainer.ALIGNMENT_CENTER
	_text.add_theme_constant_override("separation", 10)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.size = Vector2(curr_radius * 1.6, curr_radius * 1.4)
	_text.position = -_text.size / 2.0
	_text.pivot_offset = _text.size / 2.0
	prizes.add_child(_text)
	_print_line(AbilityType.RARITY_NAMES[ability.rarity].to_upper(), 46, AbilityType.RARITY_COLORS[ability.rarity])
	_print_line(ability.display_name.to_upper(), 92, ability.color())
	_print_line(run.describe(ability), 46, Color.WHITE)
	if not run.claimed_new:
		_print_line("LEVEL %d" % run.ability_level(ability), 46, AbilityType.RARITY_COLORS[AbilityType.Rarity.EPIC])


func _print_line(text: String, font_size: int, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", INK)
	label.add_theme_constant_override("outline_size", maxi(font_size / 4, 14))
	label.add_theme_constant_override("line_spacing", -8)
	_text.add_child(label)


func check_prizes(_from: Vector2, _to: Vector2, _coin_radius: float) -> void:
	if not ended and scratched_fraction() >= reveal_at:
		_reveal()


func _reveal() -> void:
	ended = true
	player.can_act = false
	var tween := create_tween()
	tween.tween_method(func(radius: float) -> void: reveal_area(Vector2.ZERO, radius), 0.0, curr_radius * 1.5, 0.45)
	tween.tween_callback(func() -> void: feedback.on_result(true))
	tween.tween_property(_text, "scale", Vector2.ONE * 1.12, 0.12)
	tween.tween_property(_text, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_show_choices)


func _show_choices() -> void:
	next_level_button.text = "Next Round"
	next_level_button.show()
	ButtonFx.attract(next_level_button)
	_show_abilities(false)


func _on_next_level_button_pressed() -> void:
	GlobalVariables.run.next_round()
	get_tree().change_scene_to_file(GlobalVariables.SHOP_SCENE)
