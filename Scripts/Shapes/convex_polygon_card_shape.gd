@tool
@abstract
class_name ConvexPolygonCardShape extends PolygonCardShape

## A PolygonCardShape that is known to be CONVEX (triangle, square...),
## which allows exact, cheaper edge math: each edge is a half-plane.
## Subclasses still only supply _unit_vertices().


func _nearest_edge(p: Vector2) -> int:
	var best := 0
	var best_d := -INF
	for i in _verts.size():
		var d := _normals[i].dot(p) - _offsets[i]
		if d > best_d:
			best_d = d
			best = i
	return best


# Max over the edges' half-plane distances: exact inside a convex shape.
func signed_distance(p: Vector2, size: float) -> float:
	_build(size)
	var i := _nearest_edge(p)
	return _normals[i].dot(p) - _offsets[i]


func outward_normal_near(p: Vector2, size: float) -> Vector2:
	_build(size)
	return _normals[_nearest_edge(p)]


# Clip the ray against every edge's half-plane, moved inward by inset.
func ray_exit(from: Vector2, dir: Vector2, size: float, inset: float) -> float:
	_build(size)
	var t_enter := 0.0
	var t_exit := INF
	for i in _verts.size():
		var facing := _normals[i].dot(dir)
		var room := _offsets[i] - inset - _normals[i].dot(from)
		if is_zero_approx(facing):
			if room < 0.0:
				return -1.0  # running parallel, outside this edge
		elif facing > 0.0:
			t_exit = minf(t_exit, room / facing)
		else:
			t_enter = maxf(t_enter, room / facing)
	if t_exit == INF or t_enter > t_exit:
		return -1.0
	return t_exit
