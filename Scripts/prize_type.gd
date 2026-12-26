@tool
class_name PrizeType extends Resource

## One kind of good symbol that can hide under the foil. Make a new .tres per
## symbol (see Resources/Prizes/) and add it to the card generator's list,
## worst first.

@export var display_name: String = "Prize"
## Which frame of Assets/Prizes.png it uses. Also its id: two symbols are
## "the same kind" when their frames match.
@export var frame: int = 0
## What one is worth on a level 1 card, rolled between these.
@export var value_min: int = 1
@export var value_max: int = 2
## How often it's drawn compared to the other symbols, on a level 1 card.
@export var weight: float = 10.0
## Once one is on the card, the chance that the next symbol copies it.
## Lower for better symbols, so a set of them stays rare.
@export_range(0.0, 1.0, 0.01) var duplicate_chance: float = 0.2
