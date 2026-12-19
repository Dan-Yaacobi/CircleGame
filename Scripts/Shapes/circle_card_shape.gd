@tool
class_name CircleCardShape extends CardShape

## The classic round card: radius = size. Also the default for any level
## that doesn't pick a shape.


func perimeter(size: float) -> float:
	return TAU * size


func point_at(u: float, size: float) -> Vector2:
	return Vector2.from_angle(u * TAU) * size


func normal_at(u: float, _size: float) -> Vector2:
	return Vector2.from_angle(u * TAU)


func closest_u(p: Vector2, _size: float) -> float:
	return fposmod(p.angle() / TAU, 1.0)


func signed_distance(p: Vector2, size: float) -> float:
	return p.length() - size


func outward_normal_near(p: Vector2, _size: float) -> Vector2:
	return p.normalized() if p.length_squared() > 0.0 else Vector2.RIGHT


func ray_exit(from: Vector2, dir: Vector2, size: float, inset: float) -> float:
	var r := size - inset
	if r <= 0.0:
		return -1.0
	var b := from.dot(dir)
	var disc := b * b - (from.length_squared() - r * r)
	if disc < 0.0:
		return -1.0  # passes wide of the shrunk circle
	var t := -b + sqrt(disc)
	return t if t >= 0.0 else -1.0


func outline_params(segments: int) -> PackedFloat32Array:
	var params := PackedFloat32Array()
	var n := maxi(segments, 8)
	for i in n:
		params.append(float(i) / n)
	return params


func random_symmetry_rotation() -> float:
	return randf() * TAU


# Exact circle in the shader instead of a many-sided polygon.
func apply_to_material(mat: ShaderMaterial, size: float) -> void:
	mat.set_shader_parameter("card_outline_count", 0)
	mat.set_shader_parameter("card_circle_radius", size)
