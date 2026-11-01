class_name CoinType extends Resource

## A playable coin. Make a new .tres per coin (see Resources/Coins/) and add
## it to the coin select screen's `coins` list.

@export var display_name: String = "Coin"
@export_multiline var description: String = ""
@export var texture: Texture2D
## Multiplies both the orbit speed and the launch speed.
@export_range(0.3, 2.0, 0.05) var speed: float = 1.0
## The coin's player_scale — bigger coins also scratch a wider line.
@export_range(1.0, 8.0, 0.1) var size: float = 4.0
## Skews prize rolls toward the top of a card's range. 0 = fair roll.
@export_range(0.0, 5.0, 0.1) var luck: float = 0.0
