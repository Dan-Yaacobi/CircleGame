@tool
@abstract
class_name CardShape extends Resource

## The outline of a scratch card: what the coin rolls around, what it
## flicks across, and what the cover/background are clipped to.
##
## Everything here is in the card's LOCAL space, with the card's center at
## the origin. `size` is the card's ScratchCircle.curr_radius: the shape
## must fit inside a circle of that radius (the scratch mask is a square of
## side 2 * size, so anything outside it can't be scratched).
##
## The boundary is walked with a normalized arc-length parameter `u` in
## [0, 1): u = 0 is the start of the outline, u = 0.5 is halfway around it,
## and increasing u goes clockwise on screen (the coin's positive orbit
## direction). Equal steps in u are equal distances along the edge, so the
## coin rolls at a steady speed whatever the shape.
##
## To add a shape: extend PolygonCardShape (any straight-edged outline, or a
## curve traced with short edges, like the heart) or ConvexPolygonCardShape
## (faster, convex only): both only need the corner points. For a truly
## curved shape, extend this class and implement the abstract methods below.
## The coin, boundary line, scratch shaders and level all go through this
## interface only.

## Most outline points the scratch shaders accept (see card_shape.gdshaderinc).
const MAX_SHADER_POINTS: int = 64


## Length of the whole outline, in px.
@abstract func perimeter(size: float) -> float

## Point on the outline at parameter u (wraps outside [0, 1)).
@abstract func point_at(u: float, size: float) -> Vector2

## Outward unit normal of the outline at parameter u.
@abstract func normal_at(u: float, size: float) -> Vector2

## Parameter u of the outline point closest to p.
@abstract func closest_u(p: Vector2, size: float) -> float

## Distance from p to the outline: negative inside, positive outside.
## Only needs to be exact inside the shape (that's where the coin flies).
@abstract func signed_distance(p: Vector2, size: float) -> float

## Outward unit normal of the part of the outline nearest p — the edge a
## coin at p is about to hit.
@abstract func outward_normal_near(p: Vector2, size: float) -> Vector2


## Parameters to sample, in increasing order within [0, 1), when drawing
## the outline as a closed line of about `segments` pieces. Must include
## every corner, so they stay sharp.
@abstract func outline_params(segments: int) -> PackedFloat32Array


## A coin flying from `from` along unit vector `dir`: how far does it get
## before it lands, i.e. before it comes within `inset` px of an edge it's
## moving toward (the Player's landing test)? -1 if it lands before ever
## getting more than `inset` px inside. `from` is usually on the outline.
##
## The default steps along the ray using signed_distance(), so it works for
## any shape, convex or not. Shapes with a cheap exact answer override it.
func ray_exit(from: Vector2, dir: Vector2, size: float, inset: float) -> float:
	const MAX_STEPS := 160
	const MIN_STEP := 0.5
	var limit := size * 2.0 + inset  # nothing inside is farther apart than that
	var t := 0.0
	var steps := 0
	# 1) Get deeper than `inset`. Moving toward an edge first = lands early.
	while true:
		var p := from + dir * t
		var sd := signed_distance(p, size)
		if sd < -inset:
			break
		if dir.dot(outward_normal_near(p, size)) > 0.0 or t > limit or steps >= MAX_STEPS:
			return -1.0
		# sd changes at most 1 px per px moved, so this can't skip past the level.
		t += maxf(sd + inset, MIN_STEP)
		steps += 1
	# 2) Travel until back within `inset` of an edge (sphere tracing).
	var inside_t := t
	while true:
		var sd := signed_distance(from + dir * t, size)
		if sd >= -inset:
			break
		if t > limit or steps >= MAX_STEPS:
			return t
		inside_t = t
		t += maxf(-inset - sd, MIN_STEP)
		steps += 1
	# 3) Refine the crossing between the last inside step and here.
	for i in 8:
		var mid := (inside_t + t) * 0.5
		if signed_distance(from + dir * mid, size) < -inset:
			inside_t = mid
		else:
			t = mid
	return t


## Where a straight (non-aimed) flick heads: the shape's center. For a
## circle that's the middle; for polygons, the centroid.
func center(_size: float) -> Vector2:
	return Vector2.ZERO


## A random rotation that maps the shape onto itself — used to shuffle a
## level's prize layout without pushing prizes outside the card.
func random_symmetry_rotation() -> float:
	return 0.0


## The closed outline as points, for drawing.
func outline_points(size: float, segments: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for u in outline_params(segments):
		pts.append(point_at(u, size))
	return pts


## Pushes the shape into a scratch shader (see card_shape.gdshaderinc). The
## default sends a polygon outline; override for a cheaper exact version
## (as the circle does) or to send a tighter outline (as polygons do).
func apply_to_material(mat: ShaderMaterial, size: float) -> void:
	var pts := outline_points(size, MAX_SHADER_POINTS)
	set_shader_outline(mat, pts)


static func set_shader_outline(mat: ShaderMaterial, pts: PackedVector2Array) -> void:
	var count := mini(pts.size(), MAX_SHADER_POINTS)
	var padded := pts.slice(0, count)
	padded.resize(MAX_SHADER_POINTS)  # uniform array is fixed-size
	mat.set_shader_parameter("card_outline", padded)
	mat.set_shader_parameter("card_outline_count", count)
