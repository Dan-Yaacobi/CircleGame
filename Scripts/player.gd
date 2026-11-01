class_name Player extends CharacterBody2D

enum State { ORBITING, THROUGH_CENTER }

signal launched(charged: bool)  # charged = the button was held before release
signal reversed
signal landed(came_back: bool)  # came_back = reversed and returned to the rim it left

## Holding the button at least this long before releasing counts as a
## "charged" flick (used by the tutorial).
const CHARGED_HOLD_TIME: float = 0.35
var _charge_time: float = 0.0

@onready var sprite: Sprite2D = $Sprite2D

@export_group("Orbit")
@export var angular_speed: float = 2.0  # radians/sec, positive = clockwise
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
## Px/sec² — how hard the flick accelerates the coin, and how fast it
## brakes and turns around on a mid-flight reverse.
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

@onready var circle = $".."  # Circle or ScratchCircle — duck-typed (global_position, curr_radius)
@onready var camera: Camera2D = circle.get_node_or_null("Camera2D")

var angle: float = 0.0
var state: State = State.ORBITING
var launch_dir: Vector2
var is_charging: bool = false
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
var _sparks: CPUParticles2D


func _ready():
	angle = (global_position - circle.global_position).angle()
	_orbit_speed = angular_speed
	_sprite_base_scale = sprite.scale
	# The body itself is interpolated between physics ticks; the sprite's
	# own spin/wobble/bounce is set every rendered frame in _process.
	sprite.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_sparks = _make_sparks()


func _physics_process(delta):
	if delta <= 0.0:
		return  # frozen by hitstop
	match state:
		State.ORBITING:
			_process_orbit(delta)
		State.THROUGH_CENTER:
			_process_through_center(delta)


func _process(delta: float) -> void:
	if is_charging:
		_charge_time += delta
	_update_spin(delta)
	_update_sprite(delta)
	_update_shake(delta)


func _process_orbit(delta: float) -> void:
	var target_speed = angular_speed * (charge_speed_multiplier if is_charging else 1.0)
	# Frame-rate independent ease toward the target speed.
	_orbit_speed = lerpf(_orbit_speed, target_speed, 1.0 - exp(-orbit_acceleration * delta))

	angle += _orbit_speed * delta
	var target_pos = circle.global_position + circle.curr_radius * Vector2(cos(angle), sin(angle))
	velocity = (target_pos - global_position) / delta
	move_and_slide()


func _process_through_center(delta: float) -> void:
	var offset: Vector2 = global_position - circle.global_position
	var heading: Vector2 = launch_dir * signf(_fly_speed if _fly_speed != 0.0 else _fly_sign)

	# Sliding friction on the final stretch toward the rim we're heading for.
	var top_speed := launch_speed
	var dist_to_rim: float = circle.curr_radius - offset.length()
	if heading.dot(offset) > 0.0 and dist_to_rim < approach_distance:
		var t := clampf(dist_to_rim / approach_distance, 0.0, 1.0)
		top_speed *= lerpf(approach_speed_factor, 1.0, smoothstep(0.0, 1.0, t))

	# Ease-in from the flick (and braking/turning on reverse).
	_fly_speed = move_toward(_fly_speed, top_speed * _fly_sign, launch_acceleration * delta)

	velocity = launch_dir * _fly_speed
	move_and_slide()

	if circle.has_method("_on_player_crossing"):
		circle._on_player_crossing(global_position, reveal_radius)

	# Trigger on contact with the coin's edge, not its center — otherwise the
	# impact visibly lags behind where the coin looks like it hits the
	# boundary. Only while moving outward, so the start of the slide doesn't
	# count as landing back where it began.
	offset = global_position - circle.global_position
	if velocity.dot(offset) > 0.0 and offset.length() >= circle.curr_radius - reveal_radius:
		_snap_to_orbit()


func _snap_to_orbit() -> void:
	state = State.ORBITING
	var offset = (global_position - circle.global_position).normalized()
	global_position = circle.global_position + offset * circle.curr_radius
	angle = offset.angle()
	_orbit_speed = angular_speed * landing_orbit_speed_factor
	var impact_speed := absf(_fly_speed)
	_fly_speed = 0.0

	if circle.has_method("bend_boundary"):
		circle.bend_boundary(angle)
	_land_impact(offset, impact_speed)
	landed.emit(_fly_sign < 0.0)


func _land_impact(normal: Vector2, impact_speed: float) -> void:
	# Harder hits clink harder.
	var force := clampf(impact_speed / maxf(launch_speed, 1.0), 0.3, 1.0)
	_impact_normal = normal
	_impact_time = 0.0
	_wobble_amount = settle_wobble * force
	_spin *= -0.4  # the rim knocks the spin back the other way

	_shake_dir = -normal
	_shake_time = shake_duration * force

	if _sparks and spark_amount > 0:
		_sparks.global_position = global_position + normal * reveal_radius
		_sparks.reset_physics_interpolation()  # teleport, don't smear from the last spot
		_sparks.direction = -normal  # spray back into the card
		_sparks.amount = spark_amount
		_sparks.restart()

	if hitstop_duration > 0.0:
		_hitstop()


func _hitstop() -> void:
	Engine.time_scale = 0.0
	# process_always + ignore_time_scale so the timer runs while frozen. The
	# restore is bound to Engine, not this node, so it fires even if the
	# level is freed mid-freeze.
	var timer := get_tree().create_timer(hitstop_duration, true, false, true)
	timer.timeout.connect(Engine.set.bind("time_scale", 1.0))


func _exit_tree() -> void:
	Engine.time_scale = 1.0  # never leave the game frozen on a scene change


func _unhandled_input(event: InputEvent) -> void:
	if not can_act:
		return
	if state == State.THROUGH_CENTER:
		if event.is_action_pressed("shoot"):
			_fly_sign = -_fly_sign  # brake, then slide back the other way
			_spin *= -0.6
			reversed.emit()
		return
	if event.is_action_pressed("shoot"):
		is_charging = true
		_charge_time = 0.0
	elif event.is_action_released("shoot") and is_charging:
		is_charging = false
		shoot_yourself(_charge_time >= CHARGED_HOLD_TIME)


func shoot_yourself(charged: bool = false) -> void:
	if state != State.ORBITING:
		return
	if circle.has_method("can_shoot") and not circle.can_shoot():
		return
	state = State.THROUGH_CENTER
	launch_dir = (circle.global_position - global_position).normalized()
	_fly_sign = 1.0
	_fly_speed = launch_speed * launch_start_speed_factor
	# Keep the roll's spin going into the slide, plus the flick's own spin.
	_spin += slide_spin * signf(_orbit_speed if _orbit_speed != 0.0 else 1.0)
	# A little tip onto its edge as it's flicked off the rim.
	_impact_normal = launch_dir
	_impact_time = 0.0
	_wobble_amount = settle_wobble * 0.35
	if circle.has_method("_on_shoot_started"):
		circle._on_shoot_started()
	launched.emit(charged)


# Rolling: the face turns with distance travelled along the rim. Sliding:
# it keeps the spin it had and friction winds it down.
func _update_spin(delta: float) -> void:
	if state == State.ORBITING:
		var coin_radius := COIN_VISUAL_PX * 0.5 * player_scale
		var track_radius: float = maxf(circle.curr_radius - coin_radius, 0.0)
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
	var face := Transform2D(_face_rotation, Vector2.ZERO).scaled(_sprite_base_scale)
	var xf := tilt_xf * face
	xf.origin = -d * bounce / maxf(player_scale, 0.01)  # sprite.position is in scaled local space
	sprite.transform = xf
	# Edge-on metal catches less light.
	var shade := 1.0 - tilt * 0.5
	sprite.modulate = Color(shade, shade, shade)


func _update_shake(delta: float) -> void:
	if not camera:
		return
	if _shake_time > 0.0:
		_shake_time = maxf(_shake_time - delta, 0.0)
		var fade := _shake_time / shake_duration
		# A sharp directional knock that rings out, not a random rumble.
		var ring := cos((shake_duration - _shake_time) * 70.0)
		camera.offset = _shake_dir * shake_strength * fade * ring
	elif camera.offset != Vector2.ZERO:
		camera.offset = Vector2.ZERO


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
	angular_speed *= coin.speed
	launch_speed *= coin.speed
	player_scale = coin.size  # also updates reveal_radius
	_orbit_speed = angular_speed
