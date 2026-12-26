class_name CoinType extends Resource

## A playable coin. Make a new .tres per coin (see Resources/Coins/) and add
## it to the coin select screen's `coins` list.

## Its key in the save file.
@export var id: StringName
@export var display_name: String = "Coin"
## Gold it costs to unlock. 0 = unlocked from the start.
@export var unlock_price: int = 0
@export var texture: Texture2D
## Multiplies both the orbit speed and the launch speed.
@export_range(0.3, 2.0, 0.05) var speed: float = 1.0
## The coin's player_scale — bigger coins also scratch a wider line.
@export_range(1.0, 8.0, 0.1) var size: float = 4.0
## Skews prize rolls toward the top of a card's range. 0 = fair roll.
@export_range(0.0, 5.0, 0.1) var luck: float = 0.0

# Each stat's lowest and highest value over all coins, in AbilityType.Stat
# order. Widen these if a new coin goes past them.
const STAT_RANGES: Array[Vector2] = [Vector2(0.0, 3.5), Vector2(3.0, 5.5), Vector2(0.7, 1.35)]


## Where this coin stands in a stat: 0 = the weakest coin, 1 = the strongest.
func stat_fraction(stat: AbilityType.Stat) -> float:
	var value: float = [luck, size, speed][stat]
	return clampf(inverse_lerp(STAT_RANGES[stat].x, STAT_RANGES[stat].y, value), 0.0, 1.0)
