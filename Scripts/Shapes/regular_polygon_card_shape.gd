@tool
class_name RegularPolygonCardShape extends ConvexPolygonCardShape

## Triangle, square, pentagon, hexagon... Corners sit on the circle of
## radius size, with a flat edge along the bottom by default (so a triangle
## points up and a square is axis-aligned).

@export_range(3, 16, 1) var sides: int = 4:
	set(value):
		sides = maxi(value, 3)
		_invalidate()

## Extra turn (degrees, clockwise) on top of the flat-bottom orientation.
@export_range(-180.0, 180.0, 0.5) var rotation_degrees: float = 0.0:
	set(value):
		rotation_degrees = value
		_invalidate()


func _unit_vertices() -> PackedVector2Array:
	var pts := PackedVector2Array()
	# Bottom edge straddles straight down (90° in y-down space).
	var start := PI * 0.5 + PI / sides + deg_to_rad(rotation_degrees)
	for i in sides:
		pts.append(Vector2.from_angle(start + TAU * i / sides))
	return pts


func random_symmetry_rotation() -> float:
	return TAU * randi_range(0, sides - 1) / sides
