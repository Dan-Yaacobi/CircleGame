class_name PrizeAmount extends Node2D

## The hidden cash prize printed on the card. It sits under the scratch
## cover like the symbol prizes and has to be scratched off before a
## 3-of-a-kind can pay out. Put it under the level's Prizes node — the
## ScratchCircle checks every child there for try_complete_reveal().

signal amount_revealed(amount: int)

## Shown when the level runs standalone (no card bought from the shop).
@export var default_amount: int = 10
## Fraction of the badge that must be scratched before it counts.
@export_range(0.0, 1.0) var reveal_percentage: float = 0.6
## Size of the badge's scratchable area, in this node's local px.
@export var footprint_radius: float = 26.0
## The badge always sits near the middle of the card (the Prizes node's
## origin), nudged by up to this many px in a random direction each play.
## Set to a negative value to keep the position placed in the editor.
@export var center_jitter: float = 30.0

@onready var amount_label: Label = $Amount
@onready var reveal_effect: CPUParticles2D = $RevealEffect

var amount: int = 0
var revealed: bool = false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # rotated in _process
	if center_jitter >= 0.0:
		position = Vector2.from_angle(randf() * TAU) * randf() * center_jitter
	amount = GlobalVariables.current_prize if GlobalVariables.current_card else default_amount
	amount_label.text = "$%d" % amount
	# Only the number is hidden: the badge still peeks through the scratch
	# cover, but what it pays stays a secret until it's fully revealed.
	amount_label.visible = false


func _process(_delta: float) -> void:
	global_rotation = 0.0  # stay readable even though the Prizes group spins


func try_complete_reveal(scratch_circle: Node) -> void:
	if revealed:
		return
	var local_pos: Vector2 = scratch_circle.to_local(global_position)
	var radius := _scaled_footprint()
	if scratch_circle.get_revealed_fraction(local_pos, radius) < reveal_percentage:
		return
	revealed = true
	scratch_circle.reveal_area(local_pos, radius * 1.4)
	reveal_effect.emitting = true
	_pop_in_amount()
	var base := scale
	var tween := create_tween()
	tween.tween_property(self, "scale", base * 1.3, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", base, 0.2)
	amount_revealed.emit(amount)


func _pop_in_amount() -> void:
	amount_label.visible = true
	amount_label.pivot_offset = amount_label.size / 2.0
	var base_scale := amount_label.scale
	amount_label.scale = base_scale * 0.2
	amount_label.modulate.a = 0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(amount_label, "scale", base_scale, 0.35) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(amount_label, "modulate:a", 1.0, 0.12)


func _scaled_footprint() -> float:
	return footprint_radius * maxf(absf(global_scale.x), absf(global_scale.y))
