class_name ButtonFx

## Visual feedback for buttons. GlobalVariables gives every button in the game
## the hover and press part; call attract() on the one the player should click.

const PRESS_FLASH := Color(1.5, 1.5, 1.5)
const FLICKER := Color(1.6, 1.6, 1.6)
const FLICKER_ON := 0.09  # seconds of each flash
const FLICKER_REST := 0.55  # seconds between double flashes


## Swells a little on hover; squishes and flashes when pressed.
static func add_feedback(button: BaseButton) -> void:
	if button.has_meta("button_fx"):
		return
	button.set_meta("button_fx", true)
	button.mouse_entered.connect(func() -> void:
		if not button.disabled:
			bounce(button, 1.06))
	button.mouse_exited.connect(func() -> void: bounce(button, 1.0))
	button.button_down.connect(func() -> void:
		stop_attracting(button)
		button.self_modulate = PRESS_FLASH
		bounce(button, 0.9, 0.06))
	button.button_up.connect(func() -> void:
		button.self_modulate = Color.WHITE
		bounce(button, 1.06 if button.is_hovered() else 1.0))


static func bounce(button: Control, to: float, time: float = 0.14) -> void:
	button.pivot_offset = button.size / 2.0
	_replace_tween(button, "bounce_tween").tween_property(button, "scale", Vector2.ONE * to, time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Flickers like a neon sign, with a small hop, until it is pressed.
static func attract(button: BaseButton) -> void:
	var tween := _replace_tween(button, "attract_tween").set_loops()
	tween.tween_callback(_hop.bind(button, 1.06))
	for i in 2:
		tween.tween_property(button, "self_modulate", FLICKER, 0.0)
		tween.tween_interval(FLICKER_ON)
		tween.tween_property(button, "self_modulate", Color.WHITE, 0.0)
		tween.tween_interval(FLICKER_ON)
	tween.tween_callback(_hop.bind(button, 1.0))
	tween.tween_interval(FLICKER_REST)


static func stop_attracting(button: BaseButton) -> void:
	if button.has_meta("attract_tween"):
		(button.get_meta("attract_tween") as Tween).kill()
	button.self_modulate = Color.WHITE


# Hovering already holds the button's size.
static func _hop(button: BaseButton, to: float) -> void:
	if not button.is_hovered():
		bounce(button, to)


static func _replace_tween(button: Control, key: StringName) -> Tween:
	if button.has_meta(key):
		(button.get_meta(key) as Tween).kill()
	var tween := button.create_tween()
	button.set_meta(key, tween)
	return tween
