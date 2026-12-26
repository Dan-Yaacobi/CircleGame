class_name CardGenerator extends Resource

## Rolls what's hidden under a card's foil: which good symbols, what each is
## worth, and how many skulls. Everything scales with `level`, for now the
## card's own level (CardType.level).
##
## Tune it in Resources/card_generator.tres. CardLayout decides where the
## symbols go; Pot decides what they pay.

## Every good symbol, from worst to best.
@export var prize_types: Array[PrizeType] = []

@export_group("Good Symbols")
## How many good symbols a level 1 card has.
@export var base_prizes: int = 5
@export var prizes_per_level: float = 0.3
## Up to this many more, at random.
@export var extra_prizes: int = 1
## How strongly each level favors better symbols. 0 = same odds on every card.
@export var quality_per_level: float = 0.06
## The same, per point of the coin's luck.
@export var quality_per_luck: float = 0.05
## Each level adds this fraction to what every symbol is worth.
@export var value_per_level: float = 0.2

@export_group("Skulls")
@export var base_skulls: int = 4
@export var skulls_per_level: float = 0.6

@export_group("Movement")
## Chance for each symbol to move: level 1, and added per level.
@export_range(0.0, 1.0, 0.01) var base_move_chance: float = 0.35
@export_range(0.0, 1.0, 0.01) var move_chance_per_level: float = 0.1
## How far a moving symbol swings (px) and how fast, at level 1.
@export var base_move_distance: float = 8.0
@export var move_distance_per_level: float = 4.0
@export var base_move_speed: float = 1.6
@export var move_speed_per_level: float = 0.35
## From this level, moving symbols on round cards may circle the center.
@export var orbit_from_level: int = 4
@export_range(0.0, 1.0, 0.01) var orbit_chance: float = 0.25


## One thing under the foil. `type` is null for a skull.
class Item:
	var type: PrizeType
	var value: int = 0

	func is_skull() -> bool:
		return type == null


func roll(level: int, luck: float, rng: RandomNumberGenerator) -> Array[Item]:
	var items: Array[Item] = []
	var quality := (level - 1) * quality_per_level + luck * quality_per_luck
	var on_card: Array[PrizeType] = []
	for i in min_prizes(level) + rng.randi_range(0, extra_prizes):
		var item := Item.new()
		item.type = _roll_type(on_card, quality, rng)
		item.value = _roll_value(item.type, level, rng)
		on_card.append(item.type)
		items.append(item)
	for i in skull_count(level):
		items.append(Item.new())
	return items


func min_prizes(level: int) -> int:
	return base_prizes + roundi((level - 1) * prizes_per_level)


func skull_count(level: int) -> int:
	return base_skulls + roundi((level - 1) * skulls_per_level)


# First a chance to copy a symbol already on the card, then a fresh draw.
func _roll_type(on_card: Array[PrizeType], quality: float, rng: RandomNumberGenerator) -> PrizeType:
	if not on_card.is_empty():
		var twin := on_card[rng.randi_range(0, on_card.size() - 1)]
		if rng.randf() < twin.duplicate_chance:
			return twin
	var weights := PackedFloat32Array()
	for tier in prize_types.size():
		# Quality tilts the odds: the higher the tier, the more it gains.
		weights.append(prize_types[tier].weight * exp(quality * tier))
	return prize_types[rng.rand_weighted(weights)]


func _roll_value(type: PrizeType, level: int, rng: RandomNumberGenerator) -> int:
	var base := rng.randf_range(type.value_min, type.value_max)
	return maxi(roundi(base * (1.0 + (level - 1) * value_per_level)), 1)


## How a symbol on this card moves, or null if it stays put.
func roll_movement(level: int, round_card: bool, rng: RandomNumberGenerator) -> MovementBehavior:
	if rng.randf() >= base_move_chance + (level - 1) * move_chance_per_level:
		return null
	var move := MovementBehavior.new()
	move.speed = (base_move_speed + (level - 1) * move_speed_per_level) * rng.randf_range(0.75, 1.25)
	move.distance = (base_move_distance + (level - 1) * move_distance_per_level) * rng.randf_range(0.7, 1.3)
	if round_card and level >= orbit_from_level and rng.randf() < orbit_chance:
		move.type = MovementBehavior.Type.CIRCLE
		move.speed = 0.1 * level * (1.0 if rng.randf() < 0.5 else -1.0)
	else:
		move.type = [MovementBehavior.Type.VERTICAL, MovementBehavior.Type.HORIZONTAL,
				MovementBehavior.Type.DIAGONAL][rng.randi_range(0, 2)]
	return move


## The usual worth of a fully cleared card, as (low, high): 8 out of 10
## cards land between them. Used for the shop's label.
func estimate_worth(level: int, luck: float, samples: int = 300) -> Vector2i:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1  # the same label every time the shop opens
	var totals: Array[int] = []
	for i in samples:
		var pot := Pot.new()
		for item in roll(level, luck, rng):
			if not item.is_skull():
				pot.add(item.type.frame, item.value)
		totals.append(pot.total())
	totals.sort()
	return Vector2i(totals[int(samples * 0.1)], totals[int(samples * 0.9)])
