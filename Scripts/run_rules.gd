class_name RunRules extends Resource

## Everything that tunes a run: how fast it gets harder, and which abilities
## are sold for how much. Edit it in Resources/run_rules.tres.

## Every ability in the game.
@export var abilities: Array[AbilityType] = []
## Every shape a card can be rolled in.
@export var shapes: Array[ShapeType] = []

@export_group("Difficulty")
## Every round, all prices are multiplied by this again.
@export var price_growth: float = 1.15
## Cards gain a level (more prizes, more skulls) every this many rounds.
@export var rounds_per_card_level: int = 2
@export var max_card_level: int = 10

@export_group("Abilities")
## By rarity: common, rare, epic. Round 1 prices.
@export var ability_prices: Array[int] = [5, 9, 15]
@export var rarity_weights: Array[float] = [60.0, 30.0, 10.0]

@export_group("Bonus Card")
## Seconds to scratch a bonus card, from the first flick.
@export var bonus_time: float = 8.0
## The coin is this much bigger on it, so there is a fair amount to win in
## so little time.
@export var bonus_coin_size: float = 1.5
## How often a bonus card has nothing in it.
@export_range(0.0, 1.0, 0.05) var bonus_empty_chance: float = 0.2
## Its level in round 1. It rises with the rounds like any card's.
@export var bonus_level: int = 1


func find(id: StringName) -> AbilityType:
	for ability in abilities:
		if ability.id == id:
			return ability
	return null
