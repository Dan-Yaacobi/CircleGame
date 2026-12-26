class_name Player extends CharacterBody2D

enum State { ORBITING, THROUGH_CENTER }

signal launched(charged: bool)  # charged = the button was held before release
signal reversed
signal landed(came_back: bool)  # came_back = reversed and returned to the rim it left

## Holding the button at least this long before releasing counts as a
## "charged" flick (used by the tutorial).
const CHARGED_HOLD_TIME: float = 0.35
var _charge_time: float = 0.0
## A reverse click let go within this long of landing was only a reverse: it
## doesn't fire the next flick.
const HELD_LANDING_GRACE: float = 0.12
var _reverse_held: bool = false  # the reverse click hasn't been let go yet
var _hold_from_landing: bool = false  # this hold began as a reverse click

@onready var sprite: Sprite2D = $Sprite2D

@export_group("Orbit")
## Roll speed, as radians/sec around a circular card of the same size
## (positive = clockwise). On other shapes the coin keeps the same speed
## along the edge: angular_speed * card size px/sec.
@export var angular_speed: float = 2.0
@export var charge_speed_multiplier: float = 2.0
## How quickly the orbit speed eases toward its target (charging, releasing,
## recovering after a landing). Higher = snappier, lower = heavier.
@export var orbit_acceleration: float = 5.0
## Orbit speed right after landing, as a fraction of normal — the coin
## loses its momentum in the hit and rolls back up to speed.
@export_range(0.0, 1.0, 0.05) var landing_orbit_speed_factor: float = 0.35
## How fast the face turns while rolling along the rim. 1.0 = true rolling
## without slipping (very fast for a small coin on a big card).
@export_range(0.0, 1.5, 0.05) var roll_spin_scale: float = 0.6

@export_group("Launch")
@export var launch_speed: float = 400.0  # top speed across the card
## Px/sec² — how hard the flick accelerates the coin off the rim. A
## mid-flight reverse skips this: it turns around at full speed at once.
@export var launch_acceleration: float = 12000.0
## Speed the flick starts at, as a fraction of launch_speed (ease-in).
@export_range(0.0, 1.0, 0.05) var launch_start_speed_factor: float = 0.45
## Sliding friction before impact: within this many px of the rim the coin
## slows toward approach_speed_factor of its top speed (ease-out).
@export var approach_distance: float = 90.0
@export_range(0.1, 1.0, 0.05) var approach_speed_factor: float = 0.8
## Flat spin while sliding across the card (rad/sec), on top of whatever
## spin it carried from rolling. Friction winds it down over the slide.
@export var slide_spin: float = 10.0
@export var spin_friction: float = 2.5

@export_group("Aim Shot")
## Used when aim mode is on (toggled on the coin select menu): holding the
## button shows an aim line that follows the mouse instead of rolling faster.
## Widest the aim can swing away from straight-through-the-center (degrees).
## Also kept shallow enough that the coin always crosses the card.
@export_range(10.0, 89.0, 1.0) var max_aim_angle: float = 70.0
@export var aim_color: Color = Color(1.0, 0.9, 0.55)
@export var aim_dot_spacing: float = 16.0
@export var aim_fade_in_time: float = 0.1

@export_group("Coin Impact")
## How far the coin bounces back off the rim on impact (screen px).
@export var bounce_distance: float = 7.0
@export var bounce_decay: float = 9.0  # higher = bounces die out sooner
## Tilt wobble as the coin settles flat after the hit (0.4 = 40% foreshortened).
@export_range(0.0, 0.9, 0.01) var settle_wobble: float = 0.45
@export var settle_wobble_frequency: float = 34.0  # rad/sec
@export var settle_wobble_decay: float = 7.0
@export var spark_amount: int = 16
## Brief whole-game freeze on impact (seconds). 0 disables it.
@export_range(0.0, 0.2, 0.005) var hitstop_duration: float = 0.03
@export var shake_strength: float = 4.0  # px, a sharp kick along the impact
@export var shake_duration: float = 0.12

@export_group("Flight Juice")
## How much bigger the coin gets while it's flicked across the card, as if
## it hopped up off the surface (0.2 = 20% bigger at full height).
@export_range(0.0, 0.6, 0.01) var lift_scale: float = 0.2
## Springiness of that hop: higher stiffness = snappier, lower damping =
## more overshoot (pops past full size on launch, squashes small on landing).
@export var lift_stiffness: float = 280.0
@export var lift_damping: float = 13.0
## Extra upward kick on the flick (and a dip on reverse), in spring units.
@export var launch_lift_kick: float = 9.0
## Drop shadow distance at full height (screen px). 0 hides the shadow.
@export var shadow_distance: float = 12.0
@export_range(0.0, 1.0, 0.01) var shadow_alpha: float = 0.35
## Fading afterimages left behind while flying. 0 interval disables them.
@export var ghost_interval: float = 0.022
@export var ghost_lifetime: float = 0.2
@export_range(0.0, 1.0, 0.01) var ghost_alpha: float = 0.45
@export var ghost_color: Color = Color(1.0, 0.85, 0.5)
@export var launch_shake: float = 3.0  # recoil kick on the flick (px)
@export var launch_puff_amount: int = 10  # dust puffed off the rim on the flick
## Reverse (tap mid-flight): skid sparks, a white flash, a dip and a knock.
@export var reverse_spark_amount: int = 12
@export var reverse_shake: float = 4.0
@export_range(0.0, 2.0, 0.05) var reverse_flash: float = 0.9
@export_range(0.0, 0.1, 0.005) var reverse_hitstop: float = 0.0  # any freeze here delays the turn

# How big the scratch-reveal brush is per unit of player_scale — calibrated
# so the previous fixed default (reveal_radius=14 at scale=4) is unchanged.
const REVEAL_RADIUS_PER_SCALE: float = 3.5
# Coin sprite width in local px before player_scale (the original 32px art at 0.3).
const COIN_VISUAL_PX: float = 9.6

@export var player_scale: float = 4.0:
	set(value):
		player_scale = value
		scale = Vector2.ONE * player_scale
		reveal_radius = REVEAL_RADIUS_PER_SCALE * player_scale

var reveal_radius: float = 14.0  # used by circles that support scratch-reveal — kept in sync with player_scale above

# The card this coin plays on: ScratchCircle or Circle, duck-typed —
# curr_radius (card size), get_shape() -> CardShape, bend_boundary(u).
# All edge math goes through its CardShape, in the card's local space
# (the card is assumed not rotated or scaled).
@onready var circle = $".."
@onready var camera: Camera2D = circle.get_node_or_null("Camera2D")

var track_u: float = 0.0  # where along the card's edge the coin is (CardShape parameter)
var state: State = State.ORBITING
var launch_dir: Vector2
var is_charging: bool = false
var is_aiming: bool = false  # aim mode: button held, aim line showing
var aim_dir: Vector2 = Vector2.ZERO
var can_act: bool = true

var _orbit_speed: float = 0.0  # current angular speed, eases toward the target
var _fly_speed: float = 0.0  # signed speed along launch_dir (negative = reversing)
var _fly_sign: float = 1.0  # which way along launch_dir we're trying to go

var _spin: float = 0.0  # rad/sec the coin face is turning
var _face_rotation: float = 0.0
var _sprite_base_scale: Vector2

# Impact/settle animation, all driven by time since the last hit.
var _impact_time: float = INF
var _impact_normal: Vector2 = Vector2.RIGHT
var _wobble_amount: float = 0.0

var _shake_time: float = 0.0
var _shake_dir: Vector2 = Vector2.ZERO
var _shake_len: float = 0.12  # duration/strength of the shake in progress
var _shake_amp: float = 4.0
var _sparks: CPUParticles2D
var _aim_line: Node2D
var _aim_alpha: float = 0.0
var _prev_physics_pos: Vector2  # for drawing the aim line at the interpolated position

var _lift: float = 0.0  # 0 = flat on the rim, 1 = hopped up mid-flight (spring)
var _lift_vel: float = 0.0
var _flash: float = 0.0  # extra brightness, decays
var _ghost_timer: float = 0.0
var _shadow: Sprite2D
var _puff: CPUParticles2D


func _ready():
	var start := _to_card(global_position)
	track_u = _shape().closest_u(start, _size()) if start.length_squared() > 0.01 else 0.0
	_orbit_speed = angular_speed
	_sprite_base_scale = sprite.scale
	# The body itself is interpolated between physics ticks; the sprite's
	# own spin/wobble/bounce is set every rendered frame in _process.
	sprite.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_sparks = _make_sparks()
	_puff = _make_puff()
	_shadow = _make_shadow()
	_aim_line = _make_aim_line()
	_prev_physics_pos = global_position


func _physics_process(delta):
	if delta <= 0.0:
		return  # frozen by hitstop
	_prev_physics_pos = global_position
	match state:
		State.ORBITING:
			_process_orbit(delta)
		State.THROUGH_CENTER:
			_process_through_center(delta)


func _process(delta: float) -> void:
	if is_charging or is_aiming:
		_charge_time += delta
	_update_aim(delta)
	_update_spin(delta)
	_update_lift(delta)
	_update_ghosts(delta)
	_update_sprite(delta)
	_update_shake(delta)


func _process_orbit(delta: float) -> void:
	var target_speed = angular_speed * (charge_speed_multiplier if is_charging else 1.0)
	# Frame-rate independent ease toward the target speed.
	_orbit_speed = lerpf(_orbit_speed, target_speed, 1.0 - exp(-orbit_acceleration * delta))

	# _orbit_speed is in "radians of a same-size circle": convert to a step
	# along this shape's edge so linear speed is the same for every shape.
	var shape := _shape()
	var size := _size()
	track_u = wrapf(track_u + _orbit_speed * size / maxf(shape.perimeter(size), 0.001) * delta, 0.0, 1.0)
	var target_pos := _from_card(shape.point_at(track_u, size))
	velocity = (target_pos - global_position) / delta
	move_and_slide()


func _process_through_center(delta: float) -> void:
	var shape := _shape()
	var size := _size()
	var heading: Vector2 = launch_dir * signf(_fly_speed if _fly_speed != 0.0 else _fly_sign)

	# Sliding friction on the final stretch toward the edge we're heading for.
	var top_speed := launch_speed
	var dist_to_rim := maxf(shape.ray_exit(_to_card(global_position), _dir_to_card(heading), size, 0.0), 0.0)
	if dist_to_rim < approach_distance:
		var t := clampf(dist_to_rim / approach_distance, 0.0, 1.0)
		top_speed *= lerpf(approach_speed_factor, 1.0, smoothstep(0.0, 1.0, t))

	# Ease-in from the flick.
	_fly_speed = move_toward(_fly_speed, top_speed * _fly_sign, launch_acceleration * delta)

	velocity = launch_dir * _fly_speed
	move_and_slide()

	if circle.has_method("_on_player_crossing"):
		circle._on_player_crossing(global_position, reveal_radius)

	# Trigger on contact with the coin's edge, not its center — otherwise the
	# impact visibly lags behind where the coin looks like it hits the
	# boundary. Only while moving outward, so the start of the slide doesn't
	# count as landing back where it began.
	var local := _to_card(global_position)
	if _dir_to_card(velocity).dot(shape.outward_normal_near(local, size)) > 0.0 \
			and shape.signed_distance(local, size) >= -reveal_radius:
		# The coin moves ~20px a tick, so it has overshot the contact point:
		# back up along this tick's path to where it actually touched.
		var lo := _to_card(_prev_physics_pos)
		if shape.signed_distance(lo, size) < -reveal_radius:
			var hi := local
			for i in 8:
				var mid := (lo + hi) * 0.5
				if shape.signed_distance(mid, size) < -reveal_radius:
					lo = mid
				else:
					hi = mid
			global_position = _from_card(hi)
		_snap_to_orbit()


func _snap_to_orbit() -> void:
	state = State.ORBITING
	var shape := _shape()
	var size := _size()
	var local := _to_card(global_position)
	var normal := _dir_from_card(shape.outward_normal_near(local, size))  # the edge we hit
	track_u = shape.closest_u(local, size)
	global_position = _from_card(shape.point_at(track_u, size))
	_orbit_speed = angular_speed * landing_orbit_speed_factor
	var impact_speed := absf(_fly_speed)
	_fly_speed = 0.0

	if circle.has_method("bend_boundary"):
		circle.bend_boundary(track_u)
	_land_impact(normal, impact_speed)
	# Still holding the click that reversed it: carry on as a normal hold.
	if _reverse_held and can_act and Input.is_action_pressed("shoot"):
		_begin_hold(true)
	_reverse_held = false
	landed.emit(_fly_sign < 0.0)


func _land_impact(normal: Vector2, impact_speed: float) -> void:
	# Harder hits clink harder.
	var force := clampf(impact_speed / maxf(launch_speed, 1.0), 0.3, 1.0)
	_impact_normal = normal
	_impact_time = 0.0
	_wobble_amount = settle_wobble * force
	_spin *= -0.4  # the rim knocks the spin back the other way

	add_shake(-normal, shake_strength, shake_duration * force)

	_burst(_sparks, global_position + normal * reveal_radius, -normal, spark_amount)  # spray back into the card

	if hitstop_duration > 0.0:
		_hitstop(hitstop_duration)


func _hitstop(duration: float) -> void:
	Engine.time_scale = 0.0
	# process_always + ignore_time_scale so the timer runs while frozen. The
	# restore is bound to Engine, not this node, so it fires even if the
	# level is freed mid-freeze.
	var timer := get_tree().create_timer(duration, true, false, true)
	timer.timeout.connect(Engine.set.bind("time_scale", 1.0))


func _exit_tree() -> void:
	Engine.time_scale = 1.0  # never leave the game frozen on a scene change


func _unhandled_input(event: InputEvent) -> void:
	if not can_act:
		return
	if state == State.THROUGH_CENTER:
		if event.is_action_pressed("shoot"):
			_reverse_held = true
			_reverse()
		elif event.is_action_released("shoot"):
			_reverse_held = false
		return
	if event.is_action_pressed("shoot"):
		_begin_hold()
	elif event.is_action_released("shoot"):
		if _hold_from_landing and _charge_time < HELD_LANDING_GRACE:
			is_charging = false
			_cancel_aim()
			return
		var charged := _charge_time >= CHARGED_HOLD_TIME
		if is_aiming:
			_cancel_aim()
			shoot_yourself(charged, aim_dir)
		elif is_charging:
			is_charging = false
			shoot_yourself(charged)


# The button is down on the rim: roll faster, or show the aim line.
func _begin_hold(from_landing: bool = false) -> void:
	_hold_from_landing = from_landing
	_charge_time = 0.0
	if GlobalVariables.aim_mode:
		is_aiming = true
		_aim_alpha = 0.0
		aim_dir = _compute_aim_dir(_render_position())
	else:
		is_charging = true


# Tap mid-flight: the coin is instantly heading back at full speed. The
# weight of the turn is only visual (sparks, flash, dip, wobble, knock).
func _reverse() -> void:
	var heading := launch_dir * _fly_sign  # the way we were going
	_fly_sign = -_fly_sign
	_fly_speed = launch_speed * _fly_sign
	_ghost_timer = 0.0  # an afterimage marks the spot where it turned
	_spin *= -0.6
	# Skid sparks spray on ahead, the coin flashes and dips onto the card,
	# and the camera takes a knock in the old direction.
	_burst(_sparks, global_position + heading * reveal_radius * 0.6, heading, reverse_spark_amount)
	add_shake(heading, reverse_shake, 0.12)
	_flash = reverse_flash
	_lift_vel -= launch_lift_kick * 0.8
	_impact_normal = heading
	_impact_time = 0.0
	_wobble_amount = settle_wobble * 0.6
	if reverse_hitstop > 0.0:
		_hitstop(reverse_hitstop)
	reversed.emit()


## dir = direction to fly in; zero means straight through the center.
func shoot_yourself(charged: bool = false, dir: Vector2 = Vector2.ZERO) -> void:
	if state != State.ORBITING:
		return
	if circle.has_method("can_shoot") and not circle.can_shoot():
		return
	state = State.THROUGH_CENTER
	launch_dir = dir.normalized() if dir != Vector2.ZERO else _center_dir(global_position)
	_fly_sign = 1.0
	_fly_speed = launch_speed * launch_start_speed_factor
	# Keep the roll's spin going into the slide, plus the flick's own spin.
	_spin += slide_spin * signf(_orbit_speed if _orbit_speed != 0.0 else 1.0)
	# A little tip onto its edge as it's flicked off the rim.
	_impact_normal = launch_dir
	_impact_time = 0.0
	_wobble_amount = settle_wobble * 0.35
	# Hop up off the rim with a puff of dust and a little recoil.
	_lift_vel += launch_lift_kick
	_ghost_timer = 0.0
	_burst(_puff, global_position - launch_dir * reveal_radius * 0.5, -launch_dir, launch_puff_amount)
	add_shake(-launch_dir, launch_shake, 0.1)
	if circle.has_method("_on_shoot_started"):
		circle._on_shoot_started()
	launched.emit(charged)


# Where the coin is actually drawn this frame (physics interpolation lags
# the body's real position by up to one tick).
func _render_position() -> Vector2:
	return _prev_physics_pos.lerp(global_position, Engine.get_physics_interpolation_fraction())


# Aim toward the mouse, clamped to a cone around the straight shot (toward
# the card's center). The cone also never gets so shallow that the path
# stays inside the landing band near the edge — otherwise the coin would
# "land" mid-flight. Shape-agnostic: shrinks the angle until the path dips
# at least two coin radii inside the card.
func _compute_aim_dir(from: Vector2) -> Vector2:
	var straight := _center_dir(from)
	var to_mouse := get_global_mouse_position() - from
	if to_mouse.length_squared() < 1.0:
		return straight
	var max_angle := deg_to_rad(max_aim_angle)
	var wanted := clampf(straight.angle_to(to_mouse), -max_angle, max_angle)
	if _aim_crosses_card(from, straight.rotated(wanted)):
		return straight.rotated(wanted)
	# Bisect between straight (valid) and wanted (not). On a convex card the
	# valid directions are one cone, so this finds its edge exactly; on a
	# star or heart it finds a valid angle near it.
	var ok := 0.0
	var bad := wanted
	for i in 12:
		var mid := (ok + bad) * 0.5
		if _aim_crosses_card(from, straight.rotated(mid)):
			ok = mid
		else:
			bad = mid
	return straight.rotated(ok)


func _aim_crosses_card(from: Vector2, dir: Vector2) -> bool:
	return _shape().ray_exit(_to_card(from), _dir_to_card(dir), _size(), reveal_radius * 2.0) >= 0.0


# Where a flight from `from` along `dir` hits the edge (same contact test as
# _process_through_center: the coin's edge meeting the boundary).
func _aim_landing_point(from: Vector2, dir: Vector2) -> Vector2:
	var t := _shape().ray_exit(_to_card(from), _dir_to_card(dir), _size(), reveal_radius)
	return from + dir * maxf(t, 0.0)


# --- Card geometry helpers (see CardShape) -------------------------------

func _shape() -> CardShape:
	return circle.get_shape()


func _size() -> float:
	return circle.curr_radius


func _to_card(global_point: Vector2) -> Vector2:
	return circle.to_local(global_point)


func _from_card(local_point: Vector2) -> Vector2:
	return circle.to_global(local_point)


func _dir_to_card(global_dir: Vector2) -> Vector2:
	return circle.global_transform.basis_xform_inv(global_dir).normalized()


func _dir_from_card(local_dir: Vector2) -> Vector2:
	return circle.global_transform.basis_xform(local_dir).normalized()


# The straight (non-aimed) flick direction from `from`: through the center.
func _center_dir(from: Vector2) -> Vector2:
	return (_from_card(_shape().center(_size())) - from).normalized()


func _cancel_aim() -> void:
	is_aiming = false
	_aim_alpha = 0.0
	_aim_line.strength = 0.0


func _update_aim(delta: float) -> void:
	if not is_aiming:
		return
	if not can_act or state != State.ORBITING:
		_cancel_aim()
		return
	var from := _render_position()
	aim_dir = _compute_aim_dir(from)
	_aim_alpha = move_toward(_aim_alpha, 1.0, delta / maxf(aim_fade_in_time, 0.001))
	var coin_radius := COIN_VISUAL_PX * 0.5 * player_scale
	_aim_line.global_position = from
	_aim_line.color = aim_color
	_aim_line.spacing = aim_dot_spacing
	_aim_line.start_offset = coin_radius + 6.0
	_aim_line.marker_radius = coin_radius * 0.85
	_aim_line.end_point = _aim_landing_point(from, aim_dir) - from
	_aim_line.strength = _aim_alpha


func _make_aim_line() -> Node2D:
	var line: Node2D = preload("res://Scripts/aim_line.gd").new()
	line.top_level = true  # screen px, unaffected by the coin's scale
	line.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # placed every frame
	add_child(line)
	move_child(line, 0)  # draw under the coin sprite
	return line


# Rolling: the face turns with distance travelled along the rim. Sliding:
# it keeps the spin it had and friction winds it down.
func _update_spin(delta: float) -> void:
	if state == State.ORBITING:
		var coin_radius := COIN_VISUAL_PX * 0.5 * player_scale
		var track_radius: float = maxf(_size() - coin_radius, 0.0)
		# Rolling on the inside of a ring turns the face against the orbit.
		var roll_spin := -_orbit_speed * track_radius / maxf(coin_radius, 1.0) * roll_spin_scale
		_spin = lerpf(_spin, roll_spin, 1.0 - exp(-10.0 * delta))
	else:
		_spin = lerpf(_spin, 0.0, 1.0 - exp(-spin_friction * delta))
	_face_rotation = wrapf(_face_rotation + _spin * delta, -PI, PI)


# Rigid coin: the sprite only ever rotates, tilts (foreshortens along one
# axis as it wobbles flat) and shifts for the bounce — it never stretches.
func _update_sprite(delta: float) -> void:
	_impact_time += delta
	var t := _impact_time

	# Settle wobble: foreshortened along the impact axis, dying out fast.
	var tilt := 0.0
	if t < 2.0:
		tilt = _wobble_amount * exp(-settle_wobble_decay * t) * absf(sin(settle_wobble_frequency * t))

	# Bounce back off the rim: a couple of shrinking hops toward the center.
	var bounce := 0.0
	if t < 2.0 and state == State.ORBITING:
		bounce = bounce_distance * exp(-bounce_decay * t) * absf(sin(28.0 * t + 0.6))

	var d := _impact_normal.normalized()
	var squeeze := 1.0 - tilt
	# Tilt matrix T = I + (squeeze - 1) * d dᵀ, applied after the face rotation.
	var k := squeeze - 1.0
	var tilt_x := Vector2(1.0 + k * d.x * d.x, k * d.x * d.y)
	var tilt_y := Vector2(k * d.x * d.y, 1.0 + k * d.y * d.y)
	var tilt_xf := Transform2D(tilt_x, tilt_y, Vector2.ZERO)
	var hop := maxf(1.0 + lift_scale * _lift, 0.8)
	var face := Transform2D(_face_rotation, Vector2.ZERO).scaled(_sprite_base_scale * hop)
	var xf := tilt_xf * face
	xf.origin = -d * bounce / maxf(player_scale, 0.01)  # sprite.position is in scaled local space
	sprite.transform = xf
	# Edge-on metal catches less light; a reverse flashes it bright.
	_flash = lerpf(_flash, 0.0, 1.0 - exp(-14.0 * delta))
	var shade := 1.0 - tilt * 0.5 + _flash
	sprite.modulate = Color(shade, shade, shade)

	# Drop shadow slides out from under the coin the higher it hops.
	var height := clampf(_lift, 0.0, 1.5)
	_shadow.visible = shadow_distance > 0.0 and height > 0.01
	if _shadow.visible:
		var sxf := xf
		sxf.origin += Vector2(0.4, 1.0) * shadow_distance * height / maxf(player_scale, 0.01)
		_shadow.transform = sxf
		_shadow.modulate = Color(0, 0, 0, shadow_alpha * minf(height, 1.0))


## A directional camera knock (px, seconds). A stronger shake in progress
## isn't cut short by a weaker one.
func add_shake(dir: Vector2, strength: float, duration: float) -> void:
	if _shake_time > 0.0 and _shake_amp * (_shake_time / _shake_len) > strength:
		return
	_shake_dir = dir.normalized() if dir != Vector2.ZERO else Vector2.from_angle(randf() * TAU)
	_shake_amp = strength
	_shake_len = maxf(duration, 0.001)
	_shake_time = _shake_len


func _update_shake(delta: float) -> void:
	if not camera:
		return
	if _shake_time > 0.0:
		_shake_time = maxf(_shake_time - delta, 0.0)
		var fade := _shake_time / _shake_len
		# A sharp directional knock that rings out, not a random rumble.
		var ring := cos((_shake_len - _shake_time) * 70.0)
		camera.offset = _shake_dir * _shake_amp * fade * ring
	elif camera.offset != Vector2.ZERO:
		camera.offset = Vector2.ZERO


# Hop height: a spring toward "up" while flying and "down" on the rim, so
# the flick overshoots and the landing squashes a touch below normal size.
func _update_lift(delta: float) -> void:
	var target := 1.0 if state == State.THROUGH_CENTER else 0.0
	_lift_vel += ((target - _lift) * lift_stiffness - _lift_vel * lift_damping) * delta
	_lift += _lift_vel * delta


# Fading afterimages along the flight path, fainter as the coin slows.
func _update_ghosts(delta: float) -> void:
	if state != State.THROUGH_CENTER or ghost_interval <= 0.0 or delta <= 0.0:
		return
	_ghost_timer -= delta
	if _ghost_timer > 0.0:
		return
	_ghost_timer = ghost_interval
	var speed_t := clampf(absf(_fly_speed) / maxf(launch_speed, 1.0), 0.0, 1.0)
	if speed_t < 0.15:
		return
	var ghost := Sprite2D.new()
	_copy_look(ghost)
	ghost.top_level = true
	ghost.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var xf := global_transform * sprite.transform
	xf.origin += _render_position() - global_position
	ghost.transform = xf
	ghost.modulate = Color(ghost_color, ghost_alpha * speed_t)
	add_child(ghost)
	move_child(ghost, 0)  # under the coin
	var tween := ghost.create_tween().set_parallel()
	tween.tween_property(ghost, "modulate:a", 0.0, ghost_lifetime)
	tween.tween_property(ghost, "scale", ghost.scale * 0.7, ghost_lifetime)
	tween.chain().tween_callback(ghost.queue_free)


func _copy_look(target: Sprite2D) -> void:
	target.texture = sprite.texture
	target.hframes = sprite.hframes
	target.vframes = sprite.vframes
	target.frame = sprite.frame


func _make_shadow() -> Sprite2D:
	var s := Sprite2D.new()
	_copy_look(s)
	s.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	s.visible = false
	add_child(s)
	move_child(s, sprite.get_index())  # just under the coin
	return s


func _burst(p: CPUParticles2D, at: Vector2, dir: Vector2, amount: int) -> void:
	if not p or amount <= 0:
		return
	p.global_position = at
	p.reset_physics_interpolation()  # teleport, don't smear from the last spot
	p.direction = dir
	p.amount = amount
	p.restart()


func _make_puff() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.35
	p.local_coords = false
	p.spread = 55.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 200.0
	p.damping_min = 300.0
	p.damping_max = 500.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 6.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 1.0])
	ramp.colors = PackedColorArray([Color(1, 0.95, 0.85, 0.8), Color(1, 0.9, 0.7, 0.0)])
	p.color_ramp = ramp
	p.top_level = true
	p.z_index = 4
	add_child(p)
	return p


func _make_sparks() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.28
	p.local_coords = false
	p.spread = 70.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 140.0
	p.initial_velocity_max = 320.0
	p.damping_min = 400.0
	p.damping_max = 700.0
	p.scale_amount_min = 2.5
	p.scale_amount_max = 4.5
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 0.9), Color(1, 0.85, 0.4), Color(1, 0.6, 0.2, 0.0)])
	p.color_ramp = ramp
	p.top_level = true  # unaffected by the coin's scale/rotation
	p.z_index = 5
	add_child(p)
	return p


## Applies the chosen coin's look and stats. Called by the level on start;
## the coin's speed multiplies whatever speeds the level set on the Player.
func apply_coin(coin: CoinType) -> void:
	if not coin:
		return
	if coin.texture:
		sprite.texture = coin.texture
		sprite.hframes = 1
		sprite.vframes = 1
		sprite.frame = 0
		# Same on-screen size for any texture resolution.
		_sprite_base_scale = Vector2.ONE * (COIN_VISUAL_PX / coin.texture.get_width())
		sprite.scale = _sprite_base_scale
		if _shadow:
			_copy_look(_shadow)
	angular_speed *= coin.speed
	launch_speed *= coin.speed
	player_scale = coin.size  # also updates reveal_radius
	_orbit_speed = angular_speed


## Makes this coin bigger and faster than its own stats, for this scene only.
func boost(size_factor: float, speed_factor: float) -> void:
	player_scale *= size_factor
	angular_speed *= speed_factor
	launch_speed *= speed_factor
	launch_acceleration *= speed_factor
	_orbit_speed = angular_speed
