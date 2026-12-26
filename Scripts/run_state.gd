class_name RunState extends RefCounted

## The run in progress. Each round: buy and scratch an easy, medium or hard card, then
## buy one of three ability tickets, play a free bonus card (only if no skull
## was revealed), or skip. It ends when no card is
## affordable, or when the player cashes out.

var rules: RunRules

var active: bool = false
var round_number: int = 1
var coin: CoinType
var abilities: Array[AbilityType] = []
var levels: Dictionary[StringName, int] = {}  # by AbilityType.id
var streak: int = 0  # cards fully cleared in a row (Hot Streak)

var card_pool: Array[CardType] = []  # every difficulty the stand sells
var card_offers: Array[CardType] = []
var shape_offers: Array[ShapeType] = []  # the shape of each card on offer
var ticket_offers: Array[AbilityType] = []  # what each ticket is hiding
var claimed: AbilityType  # the ticket just bought, still to be scratched
var bonus_offered: bool = false  # the last card was scratched without revealing a skull
var claimed_new: bool = false  # false = it raised one you had a level


func _init(p_rules: RunRules) -> void:
	rules = p_rules


func start(p_coin: CoinType) -> void:
	active = true
	round_number = 1
	coin = p_coin
	abilities.clear()
	levels.clear()
	streak = 0
	card_offers.clear()
	shape_offers.clear()
	ticket_offers.clear()
	claimed = null
	bonus_offered = false


func next_round() -> void:
	round_number += 1
	card_offers.clear()
	shape_offers.clear()
	ticket_offers.clear()
	claimed = null
	bonus_offered = false


# --- Prices and difficulty -----------------------------------------------

func _priced(base: int, in_round: int) -> int:
	return roundi(base * pow(rules.price_growth, in_round - 1))


func card_price(card: CardType) -> int:
	return _priced(card.price, round_number)


func card_level(card: CardType) -> int:
	return _leveled(card.level)


func bonus_level() -> int:
	return _leveled(rules.bonus_level)


func _leveled(base: int) -> int:
	@warning_ignore("integer_division")
	var bonus := (round_number - 1) / rules.rounds_per_card_level
	return maxi(mini(base + bonus, rules.max_card_level), base)


func ability_price(ability: AbilityType) -> int:
	return _priced(rules.ability_prices[ability.rarity], round_number)


## The cheapest card sold this round, or `rounds_ahead` rounds from now.
func cheapest_card_price(rounds_ahead: int = 0) -> int:
	var cheapest := 0
	for card in card_pool:
		var price := _priced(card.price, round_number + rounds_ahead)
		cheapest = price if cheapest == 0 else mini(cheapest, price)
	return cheapest


## Whether an ability can be bought and still leave enough for a card next
## round. Otherwise buying it would end the run, and lose it right away.
func can_buy_ability(ability: AbilityType, money: int) -> bool:
	return money >= ability_price(ability) + cheapest_card_price(1)


# --- Offers ----------------------------------------------------------------

## Rolls this round's cards, once: every difficulty, each in a random shape.
## No two get the same one while there are enough shapes.
func roll_cards() -> void:
	if not card_offers.is_empty():
		return
	card_offers.assign(card_pool)
	card_offers.sort_custom(func(a: CardType, b: CardType) -> bool: return a.price < b.price)
	var shapes: Array[ShapeType] = []
	for card in card_offers:
		if shapes.is_empty():
			shapes.assign(rules.shapes)
			shapes.shuffle()
		shape_offers.append(shapes.pop_back())


## Rolls one ability ticket per stat. A stat with nothing left to give is
## left out.
func roll_tickets() -> void:
	ticket_offers.clear()
	for stat: AbilityType.Stat in AbilityType.Stat.values():
		var ability := _roll_ability(stat)
		if ability:
			ticket_offers.append(ability)


func _roll_ability(stat: AbilityType.Stat) -> AbilityType:
	var by_rarity: Array[Array] = [[], [], []]
	for ability in rules.abilities:
		if ability.stat != stat or levels.get(ability.id, 0) >= AbilityType.MAX_LEVEL:
			continue
		by_rarity[ability.rarity].append(ability)
	var weights := PackedFloat32Array()
	for rarity in by_rarity.size():
		weights.append(0.0 if by_rarity[rarity].is_empty() else rules.rarity_weights[rarity])
	var rolled := RandomNumberGenerator.new().rand_weighted(weights)
	if rolled < 0:
		return null
	return by_rarity[rolled].pick_random()


# --- Abilities -----------------------------------------------------------

## Takes a bought ability. It counts right away; scratching only shows it.
## One you have goes up a level.
func claim(ability: AbilityType) -> void:
	claimed = ability
	claimed_new = ability not in abilities
	if claimed_new:
		abilities.append(ability)
		levels[ability.id] = 1
	else:
		levels[ability.id] = mini(levels[ability.id] + 1, AbilityType.MAX_LEVEL)


func ability_level(ability: AbilityType) -> int:
	return levels.get(ability.id, 1)


## Strength of an ability in play, 0 if the player doesn't have it.
func power(id: StringName) -> float:
	if active:
		for ability in abilities:
			if ability.id == id:
				return ability.power(coin, ability_level(ability))
	return 0.0


func describe(ability: AbilityType) -> String:
	return ability.describe(coin, ability_level(ability))
