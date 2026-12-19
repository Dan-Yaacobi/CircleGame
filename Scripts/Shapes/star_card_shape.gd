@tool
class_name StarCardShape extends PolygonCardShape

## A pointy star: its tips sit on the circle of radius size, one pointing
## straight up by default.

@export_range(3, 12, 1) var points: int = 5:
	set(value):
		points = maxi(value, 3)
		_invalidate()

## How far in the notches between tips reach, as a fraction of the tips'
## radius. Lower = spikier (and less card to scratch).
@export_range(0.2, 0.95, 0.01) var inner_ratio: float = 0.55:
	set(value):
		inner_ratio = value
		_invalidate()

## Extra turn (degrees, clockwise) on top of the tip-up orientation.
@export_range(-180.0, 180.0, 0.5) var rotation_degrees: float = 0.0:
	set(value):
		rotation_degrees = value
		_invalidate()


func _unit_vertices() -> PackedVector2Array:
	var pts := PackedVector2Array()
	var start := -PI * 0.5 + deg_to_rad(rotation_degrees)  # first tip straight up
	for i in points * 2:
		var r := 1.0 if i % 2 == 0 else inner_ratio
		pts.append(Vector2.from_angle(start + PI * i / points) * r)
	return pts


func random_symmetry_rotation() -> float:
	return TAU * randi_range(0, points - 1) / points
