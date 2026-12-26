class_name CardType extends Resource

## One difficulty of scratch card the shop sells. Its shape is rolled apart
## from it (ShapeType). Make a new .tres per difficulty (see Resources/Cards/)
## and add it to the shop's `cards` list.

@export var display_name: String = "Card"
@export var price: int = 5
## How good and how dangerous the card is. The generator rolls its symbols,
## their values and its skulls from this (see CardGenerator).
@export_range(1, 20, 1) var level: int = 1
## Makes the scratch area bigger or smaller, whatever its shape.
@export_range(0.5, 1.5, 0.005) var size: float = 1.0
@export var color: Color = Color.WHITE  # accent for the name label
@export_file("*.tscn") var level_scene: String
@export_group("Art")
@export var icons: Dictionary[StringName, Texture2D] = {}  # by ShapeType.id
## Name on the card's title ribbon.
@export var title: String = ""
@export var frame: Texture2D
@export var background: Texture2D
