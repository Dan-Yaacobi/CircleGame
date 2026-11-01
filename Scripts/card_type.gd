class_name CardType extends Resource

## One kind of scratch card the shop can sell. Make a new .tres per card
## (see Resources/Cards/) and add it to the shop's `cards` list.

@export var display_name: String = "Card"
@export_multiline var description: String = ""
@export var price: int = 5
## The hidden prize is rolled between these when the card is bought.
@export var prize_min: int = 5
@export var prize_max: int = 20
@export var icon: Texture2D
@export var color: Color = Color.WHITE  # accent for the name label
@export_file("*.tscn") var level_scene: String


## Rolls the hidden prize. luck 0 is a fair (uniform) roll; higher luck
## pushes results toward prize_max: the roll is randf()^(1 / (1 + luck)),
## so average roll is 50% of the range at luck 0, 67% at 1, 80% at 3.
func roll_prize(luck: float = 0.0) -> int:
	var t := pow(randf(), 1.0 / (1.0 + maxf(luck, 0.0)))
	return int(round(lerpf(prize_min, prize_max, t)))
