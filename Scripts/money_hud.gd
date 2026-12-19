class_name MoneyHUD extends PanelContainer

## Coin icon + current money. Drop it into any CanvasLayer/Control; it
## follows GlobalVariables.money on its own.

@onready var amount_label: Label = $HBox/Amount
var _base_scale: Vector2  # whatever scale the scene placed it at


func _ready() -> void:
	_base_scale = scale
	GlobalVariables.money_changed.connect(_on_money_changed)
	_on_money_changed(GlobalVariables.money)


func _on_money_changed(amount: int) -> void:
	amount_label.text = "$%d" % amount
	# Small pop so gains/losses are noticeable.
	pivot_offset = size / 2.0
	var tween := create_tween()
	tween.tween_property(self, "scale", _base_scale * 1.15, 0.08)
	tween.tween_property(self, "scale", _base_scale, 0.12)
