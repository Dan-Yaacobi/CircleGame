@tool
class_name HeartCardShape extends PolygonCardShape

## A heart, traced with short straight edges from the classic heart curve:
## a sharp tip at the bottom and a notch between the two lobes on top.
## Scaled and centered so it just fits the circle of radius size.

## How many edges trace the curve. Keep it at or under
## CardShape.MAX_SHADER_POINTS (64) so the scratch shaders draw all of it.
@export_range(16, 64, 1) var resolution: int = 48:
	set(value):
		resolution = clampi(value, 16, MAX_SHADER_POINTS)
		_invalidate()

## How deep the notch between the lobes dips (0 = barely, 1 = classic).
@export_range(0.0, 1.5, 0.05) var notch_depth: float = 1.0:
	set(value):
		notch_depth = value
		_invalidate()


func _unit_vertices() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in resolution:
		var t := TAU * i / resolution  # t = 0 is the notch, t = PI the tip
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - notch_depth * (5.0 * cos(2.0 * t) + 2.0 * cos(3.0 * t) + cos(4.0 * t))
		pts.append(Vector2(x, -y))  # the curve is y-up; Godot is y-down
	# Center the bounding box, then scale so the farthest point is at 1.
	var bounds := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		bounds = bounds.expand(p)
	var mid := bounds.get_center()
	var reach := 0.0
	for i in pts.size():
		pts[i] -= mid
		reach = maxf(reach, pts[i].length())
	for i in pts.size():
		pts[i] /= reach
	return pts


# No turn maps a heart onto itself: prizes keep their exact layout.
func random_symmetry_rotation() -> float:
	return 0.0
