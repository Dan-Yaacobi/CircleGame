class_name Pot extends RefCounted

## What the player has gathered on the current card. Every good symbol adds
## its value; three of a kind doubles the final reward and four triples it.
## Wild symbols join whichever set pays best.

## Bonus for having this many of one kind (more than four stays at four's).
const SET_BONUS: Dictionary[int, int] = {3: 2, 4: 3}

var value: int = 0  # before the multiplier
var extra: float = 0.0  # added by abilities: 0.5 = the payout is 50% bigger
var wilds: int = 0
var counts: Dictionary[int, int] = {}  # PrizeType.frame -> how many


func add(kind: int, amount: int, wild: bool = false) -> void:
	value += amount
	if wild:
		wilds += 1
	else:
		counts[kind] = count_of(kind) + 1


func count_of(kind: int) -> int:
	return counts.get(kind, 0)


## Each kind earns its own bonus, so two sets of three make x4.
func multiplier() -> int:
	return _best_bonus(counts.values(), wilds)


# Tries every way to hand out the wilds (there are only a few).
static func _best_bonus(sizes: Array, wilds_left: int) -> int:
	if wilds_left == 0:
		var result := 1
		for count: int in sizes:
			result *= set_bonus(count)
		return result
	var best := _best_bonus(sizes + [wilds_left], 0)  # a set of nothing but wilds
	for i in sizes.size():
		var tried := sizes.duplicate()
		tried[i] += 1
		best = maxi(best, _best_bonus(tried, wilds_left - 1))
	return best


## What cashing out right now pays.
func total() -> int:
	return roundi(value * multiplier() * (1.0 + extra))


static func set_bonus(count: int) -> int:
	return SET_BONUS.get(mini(count, 4), 1)
