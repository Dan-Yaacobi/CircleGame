extends Node2D

## Dotted aim guide for the Player's aim-shot mode: a row of marching dots
## from the coin to where it will hit the rim, plus a faint "ghost coin"
## ring at the landing spot. Top-level, positioned on the coin each frame by
## the Player; everything is drawn in screen px relative to the coin.

var color: Color = Color(1.0, 0.9, 0.55)
var spacing: float = 16.0
var start_offset: float = 0.0  # px from the coin's center where the dots begin
var end_point: Vector2 = Vector2.ZERO  # landing point, relative to the coin
var marker_radius: float = 10.0
var strength: float = 0.0:  # 0..1 fade, 0 hides it
	set(value):
		if value != strength:
			strength = value
			queue_redraw()

var _march: float = 0.0
var _time: float = 0.0


func _process(delta: float) -> void:
	if strength <= 0.0:
		return
	_time += delta
	_march = fmod(_march + delta * 36.0, spacing)  # dots drift toward the target
	queue_redraw()


func _draw() -> void:
	if strength <= 0.01:
		return
	var length := end_point.length()
	if length <= start_offset:
		return
	var dir := end_point / length
	var stop := length - marker_radius - 4.0
	var span := maxf(stop - start_offset, 1.0)
	var shadow := Color(0.0, 0.0, 0.0, 0.35)

	var d := start_offset + _march
	while d < stop:
		var t := (d - start_offset) / span
		var r := lerpf(3.2, 1.8, t)
		# Ease the first dot in as it's born and thin the line toward the end.
		var a := strength * lerpf(1.0, 0.55, t) * clampf((d - start_offset) / spacing, 0.0, 1.0)
		draw_circle(dir * d, r + 1.5, Color(shadow, shadow.a * a), true, -1.0, true)
		draw_circle(dir * d, r, Color(color, a), true, -1.0, true)
		d += spacing

	# Ghost coin where it'll land, breathing gently.
	var ring_r := marker_radius * (1.0 + 0.08 * sin(_time * 7.0))
	draw_arc(end_point, ring_r, 0.0, TAU, 40, Color(shadow, shadow.a * strength), 4.5, true)
	draw_arc(end_point, ring_r, 0.0, TAU, 40, Color(color, 0.9 * strength), 2.0, true)
	draw_circle(end_point, ring_r, Color(color, 0.12 * strength), true, -1.0, true)
