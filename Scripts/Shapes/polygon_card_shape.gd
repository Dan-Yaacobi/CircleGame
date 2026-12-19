@tool
@abstract
class_name PolygonCardShape extends CardShape

## Any straight-edged card, convex or not (a star, a heart traced with many
## short edges...). Subclasses only supply their corners (_unit_vertices);
## all the coin/edge math is done here.
##
## Corners are for size = 1 and must fit inside the unit circle (they're
## scaled by `size`, and the card must fit in a circle of radius size).
## Either winding order works. The outline must not cross itself, and the
## origin should be inside it (the impact dent pushes the edge toward it).

## Corners for size = 1. See the class notes for the rules.
@abstract func _unit_vertices() -> PackedVector2Array


# Geometry for one size, rebuilt only when the size or the shape changes.
var _cache_size: float = NAN
var _verts := PackedVector2Array()  # clockwise on screen
var _normals := PackedVector2Array()  # outward normal of edge i (verts[i] -> verts[i+1])
var _offsets := PackedFloat32Array()  # normals[i].dot(verts[i]): edge i lies on dot(n, p) = offset
var _lengths := PackedFloat32Array()
var _starts := PackedFloat32Array()  # arc length where edge i begins
var _perimeter: float = 0.0
var _centroid := Vector2.ZERO


## Subclasses call this whenever a property changes the corners.
func _invalidate() -> void:
	_cache_size = NAN
	emit_changed()


func _build(size: float) -> void:
	if size == _cache_size:
		return
	_cache_size = size
	_verts = _unit_vertices()
	var n := _verts.size()
	# Shoelace: positive = clockwise on screen (y down), the orbit direction.
	var area2 := 0.0
	var cx := 0.0
	var cy := 0.0
	for i in n:
		var a := _verts[i]
		var b := _verts[(i + 1) % n]
		var cross := a.x * b.y - b.x * a.y
		area2 += cross
		cx += (a.x + b.x) * cross
		cy += (a.y + b.y) * cross
	if area2 < 0.0:
		_verts.reverse()
	_centroid = Vector2(cx, cy) / (3.0 * area2) * size if not is_zero_approx(area2) else Vector2.ZERO
	for i in n:
		_verts[i] *= size
	_normals.resize(n)
	_offsets.resize(n)
	_lengths.resize(n)
	_starts.resize(n)
	_perimeter = 0.0
	for i in n:
		var a := _verts[i]
		var edge := _verts[(i + 1) % n] - a
		var normal := Vector2(edge.y, -edge.x).normalized()  # outward for clockwise corners
		_normals[i] = normal
		_offsets[i] = normal.dot(a)
		_lengths[i] = edge.length()
		_starts[i] = _perimeter
		_perimeter += _lengths[i]


# Which edge parameter u falls on, and how far along it (0..1).
func _edge_at(u: float) -> Vector2:  # (edge index, fraction) packed for speed
	var s := fposmod(u, 1.0) * _perimeter
	var n := _verts.size()
	for i in n:
		if s < _starts[i] + _lengths[i] or i == n - 1:
			return Vector2(i, clampf((s - _starts[i]) / maxf(_lengths[i], 0.0001), 0.0, 1.0))
	return Vector2.ZERO


# The closest edge to p: returns (edge index, fraction along it, distance²).
func _closest_edge(p: Vector2) -> Vector3:
	var n := _verts.size()
	var best := Vector3(0, 0, INF)
	for i in n:
		var a := _verts[i]
		var edge := _verts[(i + 1) % n] - a
		var t := clampf((p - a).dot(edge) / maxf(edge.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_squared_to(a + edge * t)
		if d < best.z:
			best = Vector3(i, t, d)
	return best


func _is_inside(p: Vector2) -> bool:
	# Even-odd ray crossing.
	var inside := false
	var n := _verts.size()
	var j := n - 1
	for i in n:
		var a := _verts[i]
		var b := _verts[j]
		if (a.y > p.y) != (b.y > p.y) and p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x:
			inside = not inside
		j = i
	return inside


func perimeter(size: float) -> float:
	_build(size)
	return _perimeter


func point_at(u: float, size: float) -> Vector2:
	_build(size)
	var e := _edge_at(u)
	var i := int(e.x)
	return _verts[i].lerp(_verts[(i + 1) % _verts.size()], e.y)


func normal_at(u: float, size: float) -> Vector2:
	_build(size)
	return _normals[int(_edge_at(u).x)]


func closest_u(p: Vector2, size: float) -> float:
	_build(size)
	var e := _closest_edge(p)
	var i := int(e.x)
	return fposmod((_starts[i] + e.y * _lengths[i]) / _perimeter, 1.0)


func signed_distance(p: Vector2, size: float) -> float:
	_build(size)
	var d := sqrt(_closest_edge(p).z)
	return -d if _is_inside(p) else d


# Points toward the nearest edge from inside (away from it outside), which
# also does the right thing around inward-pointing corners.
func outward_normal_near(p: Vector2, size: float) -> Vector2:
	_build(size)
	var e := _closest_edge(p)
	var i := int(e.x)
	if e.z < 0.0001:
		return _normals[i]  # right on the edge
	var nearest := _verts[i].lerp(_verts[(i + 1) % _verts.size()], e.y)
	var away := (p - nearest).normalized()
	return -away if _is_inside(p) else away


func center(size: float) -> Vector2:
	_build(size)
	return _centroid


func outline_params(segments: int) -> PackedFloat32Array:
	_build(1.0)
	var params := PackedFloat32Array()
	for i in _verts.size():
		# Subdivide each edge (so the impact dent can bend it smoothly), in
		# proportion to its length; the corner itself is always included.
		var pieces := maxi(1, roundi(segments * _lengths[i] / _perimeter))
		for k in pieces:
			params.append((_starts[i] + _lengths[i] * k / pieces) / _perimeter)
	return params


func apply_to_material(mat: ShaderMaterial, size: float) -> void:
	_build(size)
	if _verts.size() > MAX_SHADER_POINTS:
		push_warning("%s has %d corners; the scratch shaders only draw %d." % [resource_path, _verts.size(), MAX_SHADER_POINTS])
	set_shader_outline(mat, _verts)  # the exact corners, nothing in between
