class_name CardLayout

## Scatters a card's symbols: inside the outline, apart from each other, and
## clear of the center, which every flick crosses.

const EDGE_MARGIN := 14.0  # px between a symbol and the card's edge
const CENTER_CLEARANCE := 75.0  # px around the flick's crossing point
const GAP := 14.0  # px wanted between two symbols
const CANDIDATES := 18  # spots compared per symbol; more = spread more evenly
const ATTEMPTS := 12  # full layouts tried before settling for the roomiest

const MAX_MSEC := 60  # stop retrying after this long, so loading never hitches


## One position (card-local px) per entry of `radii`, the room each symbol
## needs including how far it moves.
static func place(shape: CardShape, size: float, radii: PackedFloat32Array, rng: RandomNumberGenerator) -> PackedVector2Array:
	var best := PackedVector2Array()
	var best_gap := -INF
	var started := Time.get_ticks_msec()
	for attempt in ATTEMPTS:
		var spots := PackedVector2Array()
		var tightest := INF
		for i in radii.size():
			var spot := Vector2.ZERO
			var spot_gap := -INF
			for c in CANDIDATES:
				var p := _random_spot(shape, size, radii[i], rng)
				var gap := INF
				for j in spots.size():
					gap = minf(gap, p.distance_to(spots[j]) - radii[i] - radii[j])
				if gap > spot_gap:
					spot = p
					spot_gap = gap
			spots.append(spot)
			tightest = minf(tightest, spot_gap)
		if tightest > best_gap:
			best = spots
			best_gap = tightest
		if best_gap >= GAP or Time.get_ticks_msec() - started > MAX_MSEC:
			break
	return best


static func _random_spot(shape: CardShape, size: float, radius: float, rng: RandomNumberGenerator) -> Vector2:
	var center := shape.center(size)
	var fallback := center
	var deepest := INF
	for i in 200:
		var p := Vector2(rng.randf_range(-size, size), rng.randf_range(-size, size))
		if p.distance_to(center) < CENTER_CLEARANCE + radius:
			continue
		var depth := shape.signed_distance(p, size)
		if depth <= -(radius + EDGE_MARGIN):
			return p
		if depth < deepest:
			deepest = depth
			fallback = p
	return fallback
