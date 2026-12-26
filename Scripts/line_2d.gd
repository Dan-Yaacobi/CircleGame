@tool
extends Line2D

## Draws the card's edge for whatever CardShape it's given (a circle if
## none), and dents it in where the coin hits. The line is drawn in square
## pixels on the foil's grid instead of Line2D's own smooth stroke.

const PIXEL := 4.0  # card px, `pixel_size` in scratch_cover.gdshader

var radius: float = 100.0  # the card's size (see CardShape)
var shape: CardShape
@export var segments: int = 64

## Game-juice bend: on impact, the segments near the touch point dent inward
## and spring back like a damped spring (with a little overshoot/wobble).
@export var bend_strength: float = 30.0  # px, max inward push at the touch point
## How far along the edge the dent reaches each way, as an angle on a
## circle (0.25 rad ≈ 4% of the way around, for any shape).
@export_range(0.01, PI, 0.01) var bend_spread: float = 0.25
@export var bend_falloff: float = 1.0  # higher = tighter/sharper dent around the touch point
@export var bend_stiffness: float = 500.0  # spring tension — higher snaps back faster/harder
@export var bend_damping: float = 10.0  # higher settles the wobble faster, less bounce

static var _default_shape := CircleCardShape.new()

var _outline := PackedVector2Array()
var _bend_u: float = 0.0  # where along the edge (CardShape parameter) the dent is
var _bend_intensity: float = 0.0  # spring displacement, 1.0 = full dent, oscillates through 0
var _bend_velocity: float = 0.0

func _ready():
	#width = 4.0
	_update_outline()

func _process(delta: float) -> void:
	if absf(_bend_intensity) < 0.001 and absf(_bend_velocity) < 0.001:
		return
	var accel = -bend_stiffness * _bend_intensity - bend_damping * _bend_velocity
	_bend_velocity += accel * delta
	_bend_intensity += _bend_velocity * delta
	_update_outline()

func set_radius_immediate(new_radius: float) -> void:
	radius = new_radius
	_update_outline()

func set_shape(new_shape: CardShape) -> void:
	shape = new_shape
	_update_outline()

# Call at the moment of impact, e.g. when the coin lands back on the boundary.
# u is the CardShape edge parameter of the touch point.
func bend_at(u: float, strength: float = 1.0) -> void:
	_bend_u = u
	_bend_intensity = maxf(strength, 0.0)
	_bend_velocity = 0.0
	_update_outline()

func _get_shape() -> CardShape:
	return shape if shape else _default_shape

func _update_outline():
	var s := _get_shape()
	var pts = PackedVector2Array()
	for u in s.outline_params(segments):
		var p := s.point_at(u, radius)
		var bend := _bend_offset(u)
		if bend != 0.0:
			p -= p.normalized() * bend  # toward the card's center
		pts.append(p)
	_outline = pts
	clear_points()  # nothing for Line2D itself to draw
	queue_redraw()

func _draw() -> void:
	var thick := maxf(roundf(width / PIXEL), 1.0)
	var last := Vector2.INF
	for i in _outline.size():
		var from := _outline[i]
		var to := _outline[(i + 1) % _outline.size()]
		var steps := ceili(from.distance_to(to) / (PIXEL * 0.5))
		for n in steps:
			var cell := (from.lerp(to, float(n) / steps) / PIXEL - Vector2.ONE * thick / 2.0).round()
			if cell != last:
				draw_rect(Rect2(cell * PIXEL, Vector2.ONE * thick * PIXEL), default_color)
				last = cell

func _bend_offset(u: float) -> float:
	if absf(_bend_intensity) < 0.001:
		return 0.0
	var diff = wrapf(u - _bend_u, -0.5, 0.5)
	var t = clampf(1.0 - abs(diff) / (bend_spread / TAU), 0.0, 1.0)
	return bend_strength * _bend_intensity * pow(t, bend_falloff)
