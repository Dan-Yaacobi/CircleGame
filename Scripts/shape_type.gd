class_name ShapeType extends Resource

## One shape a scratch card can come in. The stand rolls one for each
## difficulty (CardType) on offer. Make a new .tres per shape (see
## Resources/ShapeTypes/), add it to Resources/run_rules.tres, and give each
## card an icon for its `id`.

@export var id: StringName
@export var display_name: String = "Circle"
@export var shape: CardShape
## ScratchCircle.curr_radius on a card of normal size. Shapes that fill less
## of their circle need more, or the symbols don't fit.
@export var radius: float = 400.0
