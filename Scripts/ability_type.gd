class_name AbilityType extends Resource

## One ability. Its strength comes from the coin's base stat (which it never
## changes) and from its level. Make a new .tres per ability (see
## Resources/Abilities/), add it to Resources/run_rules.tres, and give its
## `id` an effect in AbilityEffects.

enum Stat { LUCK, SIZE, SPEED }
enum Rarity { COMMON, RARE, EPIC }

const MAX_LEVEL := 5
const STAT_NAMES: Array[String] = ["Luck", "Size", "Speed"]
const STAT_COLORS: Array[Color] = [Color(0.4, 0.95, 0.45), Color(1.0, 0.6, 0.25), Color(0.35, 0.75, 1.0)]
const RARITY_NAMES: Array[String] = ["Common", "Rare", "Epic"]
const RARITY_COLORS: Array[Color] = [Color(0.85, 0.85, 0.9), Color(0.8, 0.55, 1.0), Color(1.0, 0.82, 0.3)]

## What AbilityEffects looks it up by, and its key in the save file.
@export var id: StringName
@export var display_name: String = "Ability"
## {x} becomes its strength, {s} an "s" when that isn't 1.
@export_multiline var description: String = ""
@export var stat: Stat = Stat.LUCK
@export var rarity: Rarity = Rarity.COMMON

@export_group("Strength")
## Show the strength as a percentage (0.5 = 50%).
@export var percent: bool = false
## Strength at level 1 on the coin with the least / most of its stat.
@export var weak: float = 1.0
@export var strong: float = 2.0
## Added by every level after the first.
@export var per_level: float = 0.0
## Never stronger than this. 0 = no limit.
@export var maximum: float = 0.0


func power(coin: CoinType, level: int) -> float:
	var result := lerpf(weak, strong, coin.stat_fraction(stat)) + per_level * (level - 1)
	if maximum > 0.0:
		result = minf(result, maximum)
	return result if percent else roundf(result)


func describe(coin: CoinType, level: int) -> String:
	var x := power(coin, level)
	var number := "%d%%" % roundi(x * 100.0) if percent else "%d" % roundi(x)
	return description.replace("{x}", number).replace("{s}", "" if roundi(x) == 1 else "s")


func color() -> Color:
	return STAT_COLORS[stat]
