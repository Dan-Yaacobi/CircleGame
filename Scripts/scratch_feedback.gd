class_name ScratchFeedback extends Node2D

## All the juice for scratching a card: foil shavings and a scratchy sound
## while the coin tears through foil, a clink or a dull thud on landing
## (did that flick find anything?), and for a revealed symbol a chime or a
## buzz, a shockwave, a flash, a hitstop, the icon flying up into its slot
## and its coins flying into the pot. Made at runtime by ScratchCircle, as
## its child.
##
## Every sound is synthesized here, so there are no audio files to manage.

@export_group("Shavings")
## Shavings thrown per newly scratched mask pixel (capped per tick).
@export var shavings_per_px: float = 0.7
@export var max_shavings_per_tick: int = 7
@export_group("Prize Hit")
## Freeze on a revealed prize (seconds) — longer than a landing's.
@export_range(0.0, 0.3, 0.005) var prize_hitstop: float = 0.07
@export_range(0.0, 0.3, 0.005) var skull_hitstop: float = 0.11
@export var prize_shake: float = 9.0
@export var skull_shake: float = 22.0
@export_range(0.0, 1.0) var flash_alpha: float = 0.22
@export_group("Sound")
@export_range(-40.0, 6.0) var volume_db: float = -4.0
@export_range(-40.0, 6.0) var scratch_volume_db: float = -8.0

const FOIL_COLORS: Array[Color] = [
	Color(0.62, 0.64, 0.7), Color(0.78, 0.8, 0.85), Color(0.9, 0.92, 0.96), Color(0.5, 0.52, 0.58), Color(1, 1, 1)]
const GOLD := Color(1.0, 0.85, 0.3)
const RED := Color(0.95, 0.18, 0.2)
const COIN: Texture2D = preload("res://Assets/Menu/MoneyCoin.png")
const MAX_COINS := 10  # coins that fly per symbol; big prizes share them out

var level: ScratchCircle
var player: Player
var card_frame: CardFrame
var shavings_tint := Color.WHITE  # multiplies the shavings, for colored foil

var _shavings: FoilShavings
var _dust: CPUParticles2D
var _overlay: CanvasLayer  # flying icons + flash, above the card HUD
var _flash: ColorRect
var _scratch_player: AudioStreamPlayer
var _scratch_level: float = 0.0  # smoothed 0..1 scratch intensity
var _scratch_target: float = 0.0

# What the current flick has done so far, judged when it lands.
var _flick_px: float = 0.0
var _flick_hits: int = 0
var _lost_pot: bool = false  # busted: coins still in the air land nowhere

static var _sounds: Dictionary = {}


func setup(p_level: ScratchCircle) -> void:
	level = p_level
	player = level.player
	card_frame = level.card_frame
	player.launched.connect(_on_launched)
	player.landed.connect(_on_landed)


func _ready() -> void:
	z_index = 20
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_shavings = _make_shavings()
	_dust = _make_dust()
	_overlay = CanvasLayer.new()
	_overlay.layer = 3
	add_child(_overlay)
	_flash = ColorRect.new()
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.size = Vector2(1080, 1920)
	_flash.color = Color(1, 1, 1, 0)
	_overlay.add_child(_flash)
	_scratch_player = AudioStreamPlayer.new()
	_scratch_player.stream = _sound("scratch")
	_scratch_player.volume_db = -80.0
	add_child(_scratch_player)


func _process(delta: float) -> void:
	# Scratch sound follows how much foil is actually tearing right now.
	_scratch_level = lerpf(_scratch_level, _scratch_target, 1.0 - exp(-(30.0 if _scratch_target > _scratch_level else 10.0) * delta))
	_scratch_target = move_toward(_scratch_target, 0.0, delta * 6.0)
	if _scratch_level > 0.02:
		if not _scratch_player.playing:
			_scratch_player.play(randf() * 0.4)
		_scratch_player.volume_db = scratch_volume_db + linear_to_db(clampf(_scratch_level, 0.001, 1.0))
		_scratch_player.pitch_scale = 0.85 + _scratch_level * 0.35
	elif _scratch_player.playing:
		_scratch_player.stop()
	# The whole card shakes with the camera.
	if card_frame and level.camera:
		card_frame.set_shake_offset(-level.camera.offset * level.camera.zoom)


# --- While scratching ---------------------------------------------------

## Called every physics tick the coin is sliding; new_px = how much
## foil it just tore off (0 over already-scratched card), in 1/96ths of the
## card squared.
func on_scratch(world_pos: Vector2, new_px: float, brush_radius: float) -> void:
	_flick_px += new_px
	if new_px <= 0:
		return
	_scratch_target = clampf(_scratch_target + new_px * 0.08, 0.0, 1.0)
	var count := mini(int(ceil(new_px * shavings_per_px)), max_shavings_per_tick)
	var back := -player.velocity.normalized() if player.velocity.length_squared() > 1.0 else Vector2.UP
	for i in count:
		var dir := (back.rotated(randf_range(-1.3, 1.3)) + Vector2(0, -0.4)).normalized()
		var at := world_pos + Vector2.from_angle(randf() * TAU) * brush_radius * randf_range(0.3, 1.0)
		_shavings.emit(at, dir * randf_range(120.0, 380.0), FOIL_COLORS.pick_random() * shavings_tint)


func _on_launched(_charged: bool) -> void:
	_flick_px = 0.0
	_flick_hits = 0
	_play("whoosh", randf_range(0.9, 1.15), -10.0)


# Judged on landing: tore off nothing, some foil, or found something.
func _on_landed(_came_back: bool) -> void:
	var pos := player.global_position
	if _flick_hits > 0:
		_play("clink", randf_range(1.1, 1.25))
		if _flick_hits >= 2:
			_popup(pos + Vector2(0, -70), "COMBO x%d!" % _flick_hits, GOLD, 108, 1.0)
			_play("chime", 1.5, -2.0)
		return
	if _flick_px < 3:
		# Hit nothing: dull thud, a puff of dust, a gray "miss".
		_play("thud", randf_range(0.9, 1.1))
		_dust.global_position = pos
		_dust.restart()
		return
	_play("clink", randf_range(0.9, 1.05))


# --- Something revealed --------------------------------------------------

## A symbol was scratched off. count = how many of its kind (or how many
## skulls) have been found, this one included. new_bonus = the pot's
## multiplier if this find raised it, otherwise 0.
func on_prize(prize: Prize, count: int, to_lose: int, new_bonus: int) -> void:
	_flick_hits += 1
	var pos := prize.global_position
	var color := RED if prize.bad else GOLD
	_ring(pos, color, 200.0 if prize.bad else 170.0)
	_screen_flash(color)
	if prize.bad:
		_play("buzz", 1.0)
		_popup(pos + Vector2(0, -80), "SKULL! %d/%d" % [count, to_lose], RED, 94, 1.1)
		player.add_shake(Vector2.ZERO, skull_shake, 0.35)
		_hitstop(skull_hitstop)
		_spark_burst(pos, RED, 26)
	else:
		# Each one of a kind chimes higher, like climbing a scale.
		_play("chime", [1.0, 1.26, 1.5, 2.0][clampi(count - 1, 0, 3)])
		_popup(pos + Vector2(0, -80), "+$%d" % prize.value, GOLD, 100, 1.0)
		if new_bonus > 0:
			var alike := Pot.set_bonus(count) > 1 and not prize.wild and level.pot.wilds == 0
			var text := "%d ALIKE! x%d" % [count, Pot.set_bonus(count)] if alike else "WILD SET! x%d" % new_bonus
			_popup(pos + Vector2(0, -190), text, Color.WHITE, 110, 1.4)
			_play("kaching")
		player.add_shake(Vector2.ZERO, prize_shake * (1.6 if new_bonus > 0 else 1.0), 0.18)
		_hitstop(prize_hitstop)
		_spark_burst(pos, GOLD, 22)
		card_frame.flash_lights(1.4 if new_bonus > 0 else 0.8)
		_fly_coins(pos, prize.value)
	_fly_to_slot(prize)


## An ability did something: its name pops up where it happened.
func announce(text: String, world_pos: Vector2, color: Color) -> void:
	_popup(world_pos + Vector2(0, -120), text, color, 84, 1.2)
	_play("pop", 1.2)


## Big Bang: a blast this many px wide each way.
func blast(world_pos: Vector2, radius: float) -> void:
	_ring(world_pos, AbilityType.STAT_COLORS[AbilityType.Stat.SIZE], radius)
	_spark_burst(world_pos, AbilityType.STAT_COLORS[AbilityType.Stat.SIZE], 60)
	_popup(world_pos + Vector2(0, 90), "BIG BANG!", AbilityType.STAT_COLORS[AbilityType.Stat.SIZE], 110, 1.4)
	_play("thud", 0.7)
	player.add_shake(Vector2.ZERO, skull_shake, 0.35)


## Three skulls: the pot is lost.
func on_bust() -> void:
	_lost_pot = true
	card_frame.empty_pot()
	_slot_sparkle(card_frame.pot_mouth(), RED)


# The symbol's worth bursts out as coins that arc into the pot one by one.
func _fly_coins(world_pos: Vector2, amount: int) -> void:
	var count := mini(amount, MAX_COINS)
	var from := get_viewport().get_canvas_transform() * world_pos
	var to := card_frame.pot_mouth()
	for i in count:
		@warning_ignore("integer_division")
		var worth := amount * (i + 1) / count - amount * i / count  # adds up to amount
		var coin := TextureRect.new()
		coin.texture = COIN
		coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin.size = Vector2.ONE * 72.0
		coin.pivot_offset = coin.size / 2.0
		_overlay.add_child(coin)
		var burst := from + Vector2.from_angle(randf() * TAU) * randf_range(50.0, 130.0)
		var lift := Vector2(lerpf(burst.x, to.x, 0.6) + randf_range(-90, 90), to.y - randf_range(60.0, 180.0))
		var spin := randf_range(8.0, 14.0)
		var arc := func(t: float) -> void:
			coin.position = burst.lerp(lift, t).lerp(lift.lerp(to, t), t) - coin.size / 2.0
			coin.scale = Vector2(cos(t * spin), 1.0) * lerpf(1.0, 0.7, t)  # flips as it flies
		coin.position = from - coin.size / 2.0
		var tween := create_tween().set_ignore_time_scale()
		tween.tween_property(coin, "position", burst - coin.size / 2.0, 0.16) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_interval(0.04 * i)
		tween.tween_method(arc, 0.0, 1.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tween.tween_callback(func():
			coin.queue_free()
			if _lost_pot:
				return
			card_frame.add_to_pot(worth)
			_play("clink", 1.1 + 0.05 * i, -9.0))


func on_result(won: bool) -> void:
	_play("fanfare" if won else "lose", 1.0)
	if won:
		_screen_flash(GOLD, 0.35)


# The found icon leaps off the card and drops into its slot on the panel.
func _fly_to_slot(prize: Prize) -> void:
	var bad := prize.bad
	var slot := card_frame.reserve_slot(prize.frame, bad)
	if not slot:
		return
	var flyer := TextureRect.new()
	flyer.texture = CardFrame.icon_for(prize.frame)
	flyer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flyer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	flyer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flyer.size = Vector2.ONE * 64.0
	flyer.pivot_offset = flyer.size / 2.0
	_overlay.add_child(flyer)
	var from := get_viewport().get_canvas_transform() * prize.global_position
	var to := slot.get_global_rect().get_center()
	var lift := Vector2((from.x + to.x) * 0.5 + randf_range(-120, 120), minf(from.y, to.y) - 260.0)
	var arc := func(t: float) -> void:
		var a := from.lerp(lift, t)
		var b := lift.lerp(to, t)
		flyer.position = a.lerp(b, t) - flyer.size / 2.0
		flyer.scale = Vector2.ONE * lerpf(2.2, 1.0, t) * (1.0 + sin(t * PI) * 0.4)
		flyer.rotation = sin(t * PI * 2.0) * 0.4
	arc.call(0.0)
	var tween := create_tween().set_ignore_time_scale()
	tween.tween_interval(0.12)
	tween.tween_method(arc, 0.0, 1.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(func():
		flyer.queue_free()
		card_frame.fill_slot(slot)
		if bad:
			card_frame.shake_row(true)
		_play("pop", 1.4 if not bad else 0.8, -6.0)
		_slot_sparkle(to, RED if bad else GOLD))


# --- Effects -------------------------------------------------------------

func _popup(world_pos: Vector2, text: String, color: Color, font_size: int, life: float) -> void:
	var holder := Node2D.new()
	holder.global_position = world_pos
	holder.z_index = 30
	add_child(holder)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.07, 0.05, 0.09))
	label.add_theme_constant_override("outline_size", maxi(font_size / 5, 6))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(label)
	label.size = label.get_minimum_size()
	label.position = -label.size / 2.0
	holder.scale = Vector2.ONE * 0.3
	var tween := create_tween().set_ignore_time_scale()
	tween.tween_property(holder, "scale", Vector2.ONE * 1.15, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(holder, "scale", Vector2.ONE, 0.08)
	tween.parallel().tween_property(holder, "position:y", world_pos.y - 70.0, life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(holder, "modulate:a", 0.0, life * 0.4).set_delay(life * 0.6)
	tween.tween_callback(holder.queue_free)


func _ring(world_pos: Vector2, color: Color, radius: float) -> void:
	var ring := ShockRing.new()
	ring.global_position = world_pos
	ring.color = color
	ring.max_radius = radius
	add_child(ring)


func _screen_flash(color: Color, alpha: float = -1.0) -> void:
	_flash.color = Color(color, alpha if alpha >= 0.0 else flash_alpha)
	var tween := create_tween().set_ignore_time_scale()
	tween.tween_property(_flash, "color:a", 0.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _hitstop(duration: float) -> void:
	if duration <= 0.0:
		return
	Engine.time_scale = 0.0
	get_tree().create_timer(duration, true, false, true).timeout.connect(Engine.set.bind("time_scale", 1.0))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _spark_burst(world_pos: Vector2, color: Color, count: int) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = count
	p.lifetime = 0.5
	p.local_coords = false
	p.spread = 180.0
	p.gravity = Vector2(0, 500)
	p.initial_velocity_min = 220.0
	p.initial_velocity_max = 520.0
	p.damping_min = 300.0
	p.damping_max = 500.0
	p.scale_amount_min = 5.0
	p.scale_amount_max = 9.0
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color.WHITE, color, Color(color, 0.0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	p.color_ramp = ramp
	p.global_position = world_pos
	add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


func _slot_sparkle(screen_pos: Vector2, color: Color) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 14
	p.lifetime = 0.4
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 160.0
	p.initial_velocity_max = 300.0
	p.damping_min = 500.0
	p.damping_max = 700.0
	p.scale_amount_min = 6.0
	p.scale_amount_max = 10.0
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color.WHITE, Color(color, 0.0)])
	p.color_ramp = ramp
	p.position = screen_pos
	_overlay.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


func _make_shavings() -> FoilShavings:
	var p := FoilShavings.new()
	add_child(p)
	return p


func _make_dust() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 10
	p.lifetime = 0.45
	p.local_coords = false
	p.spread = 180.0
	p.gravity = Vector2(0, -60)
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 110.0
	p.damping_min = 150.0
	p.damping_max = 250.0
	p.scale_amount_min = 6.0
	p.scale_amount_max = 12.0
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.75, 0.74, 0.72, 0.8), Color(0.6, 0.6, 0.6, 0.0)])
	p.color_ramp = ramp
	add_child(p)
	return p


# --- Sound ---------------------------------------------------------------

func _play(name: String, pitch: float = 1.0, db: float = 0.0) -> void:
	var sfx := AudioStreamPlayer.new()
	sfx.stream = _sound(name)
	sfx.pitch_scale = pitch
	sfx.volume_db = volume_db + db
	add_child(sfx)
	sfx.play()
	sfx.finished.connect(sfx.queue_free)


static func _sound(name: String) -> AudioStreamWAV:
	if not _sounds.has(name):
		_sounds[name] = SfxSynth.make(name)
	return _sounds[name]


## Little flakes of foil that spin off the coin, fall and shrink away.
## (CPUParticles2D can't spawn one particle at a given spot and velocity.)
class FoilShavings extends Node2D:
	const MAX := 360
	const LIFE := 0.7
	const GRAVITY := 900.0
	const DAMPING := 2.5
	var _pos := PackedVector2Array()
	var _vel := PackedVector2Array()
	var _rot := PackedFloat32Array()
	var _spin := PackedFloat32Array()
	var _age := PackedFloat32Array()
	var _size := PackedFloat32Array()
	var _col := PackedColorArray()

	func emit(at: Vector2, velocity: Vector2, color: Color) -> void:
		if _pos.size() >= MAX:
			return
		_pos.append(at)
		_vel.append(velocity)
		_rot.append(randf() * TAU)
		_spin.append(randf_range(-14.0, 14.0))
		_age.append(0.0)
		_size.append(randf_range(4.0, 8.0))
		_col.append(color)

	func _process(delta: float) -> void:
		var i := 0
		while i < _pos.size():
			_age[i] += delta
			if _age[i] >= LIFE:
				for arr in [_pos, _vel, _rot, _spin, _age, _size, _col]:
					arr.remove_at(i)
				continue
			_vel[i] = _vel[i] * exp(-DAMPING * delta) + Vector2(0, GRAVITY * delta)
			_pos[i] += _vel[i] * delta
			_rot[i] += _spin[i] * delta
			i += 1
		queue_redraw()

	func _draw() -> void:
		for i in _pos.size():
			var t := _age[i] / LIFE
			var sz := _size[i] * (1.0 if t < 0.7 else (1.0 - t) / 0.3)
			# Flakes flash as they tumble and catch the light.
			var c := _col[i].lerp(Color.WHITE, maxf(0.0, sin(_rot[i] * 2.0)) * 0.5)
			draw_set_transform(_pos[i], _rot[i], Vector2(1.0, absf(cos(_rot[i] * 1.3)) * 0.7 + 0.3))
			draw_rect(Rect2(-sz / 2.0, -sz / 2.0, sz, sz), c)
		draw_set_transform(Vector2.ZERO)


## A shockwave ring that expands and fades out.
class ShockRing extends Node2D:
	var color := Color.WHITE
	var max_radius := 160.0
	var _t := 0.0

	func _ready() -> void:
		z_index = 25

	func _process(delta: float) -> void:
		_t += delta / 0.35
		if _t >= 1.0:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var e := 1.0 - pow(1.0 - _t, 3.0)
		var r := lerpf(10.0, max_radius, e)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(color, 1.0 - _t), lerpf(18.0, 2.0, _t))
		draw_arc(Vector2.ZERO, r * 0.7, 0.0, TAU, 40, Color(1, 1, 1, (1.0 - _t) * 0.6), lerpf(8.0, 1.0, _t))


## Builds the little sound effects from scratch (16-bit mono, 22 kHz).
class SfxSynth:
	const RATE := 22050

	static func make(name: String) -> AudioStreamWAV:
		match name:
			"scratch": return _scratch()
			"clink": return _bell([2300.0, 3610.0, 5480.0], [0.10, 0.06, 0.03], 0.25, 0.45, 0.004)
			"chime": return _bell([1046.5, 2093.0, 3140.0, 1568.0], [0.45, 0.25, 0.12, 0.3], 0.7, 0.42, 0.0)
			"pop": return _bell([880.0, 1760.0], [0.06, 0.03], 0.12, 0.35, 0.002)
			"thud": return _thud()
			"buzz": return _buzz()
			"kaching": return _kaching()
			"whoosh": return _whoosh()
			"fanfare": return _arpeggio([523.25, 659.25, 783.99, 1046.5, 1318.5], 0.09, 0.9)
			"lose": return _lose()
		return _bell([440.0], [0.2], 0.2, 0.3, 0.0)

	static func _wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
		var data := PackedByteArray()
		data.resize(samples.size() * 2)
		for i in samples.size():
			data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = RATE
		wav.stereo = false
		wav.data = data
		if loop:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = samples.size()
		return wav

	static func _buffer(seconds: float) -> PackedFloat32Array:
		var s := PackedFloat32Array()
		s.resize(int(seconds * RATE))
		return s

	# Metal: inharmonic partials with their own decays, plus a tick of noise.
	static func _bell(freqs: Array, decays: Array, seconds: float, gain: float, click: float) -> AudioStreamWAV:
		var s := _buffer(seconds)
		for i in s.size():
			var t := float(i) / RATE
			var v := 0.0
			for k in freqs.size():
				v += sin(TAU * freqs[k] * t) * exp(-t / decays[k]) / (1.0 + k * 0.6)
			if t < click:
				v += randf_range(-1.0, 1.0) * (1.0 - t / click)
			var attack := minf(t / 0.002, 1.0)
			s[i] = v * gain * attack
		return _wav(s)

	# Grainy band-passed noise, looped: foil tearing.
	static func _scratch() -> AudioStreamWAV:
		var s := _buffer(0.6)
		var low := 0.0
		var band := 0.0
		var grain := 1.0
		var f := 2.0 * sin(PI * 2600.0 / RATE)
		for i in s.size():
			if i % 160 == 0:
				grain = randf_range(0.15, 1.0) if randf() > 0.15 else 0.05
			var x := randf_range(-1.0, 1.0)
			# state-variable band-pass
			var high := x - low - 0.55 * band
			band += f * high
			low += f * band
			s[i] = band * grain * 0.55
		# fade the loop seam
		for i in 200:
			var k := float(i) / 200.0
			s[i] *= k
			s[s.size() - 1 - i] *= k
		return _wav(s, true)

	static func _thud() -> AudioStreamWAV:
		var s := _buffer(0.22)
		var phase := 0.0
		var low := 0.0
		for i in s.size():
			var t := float(i) / RATE
			var f := lerpf(150.0, 55.0, minf(t / 0.12, 1.0))
			phase += TAU * f / RATE
			low += (randf_range(-1.0, 1.0) - low) * 0.08
			s[i] = (sin(phase) * 0.8 + low * 1.5) * exp(-t / 0.05) * 0.7
		return _wav(s)

	static func _buzz() -> AudioStreamWAV:
		var s := _buffer(0.45)
		var phase := 0.0
		var low := 0.0
		for i in s.size():
			var t := float(i) / RATE
			var f := lerpf(140.0, 82.0, t / 0.45) * (1.0 + sin(TAU * 18.0 * t) * 0.03)
			phase += f / RATE
			var sq := 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
			var saw := fmod(phase * 1.01, 1.0) * 2.0 - 1.0
			low += ((sq + saw) * 0.5 - low) * 0.25
			s[i] = low * exp(-t / 0.22) * 0.5 * minf(t / 0.005, 1.0)
		return _wav(s)

	static func _kaching() -> AudioStreamWAV:
		var s := _buffer(0.9)
		for i in s.size():
			var t := float(i) / RATE
			var v := 0.0
			if t < 0.05:  # drawer clack
				v += randf_range(-1.0, 1.0) * (1.0 - t / 0.05) * 0.6
			for hit in [[0.04, 1567.98], [0.13, 2093.0]]:
				var tt: float = t - hit[0]
				if tt > 0.0:
					v += (sin(TAU * hit[1] * tt) + sin(TAU * hit[1] * 2.76 * tt) * 0.4) * exp(-tt / 0.25) * 0.45
			s[i] = v * 0.6
		return _wav(s)

	static func _whoosh() -> AudioStreamWAV:
		var s := _buffer(0.18)
		var low := 0.0
		for i in s.size():
			var t := float(i) / RATE
			var env := sin(PI * t / 0.18)
			low += (randf_range(-1.0, 1.0) - low) * lerpf(0.05, 0.3, t / 0.18)
			s[i] = low * env * 0.5
		return _wav(s)

	static func _arpeggio(notes: Array, step: float, seconds: float) -> AudioStreamWAV:
		var s := _buffer(seconds)
		for i in s.size():
			var t := float(i) / RATE
			var v := 0.0
			for n in notes.size():
				var tt := t - n * step
				if tt > 0.0:
					v += (sin(TAU * notes[n] * tt) + sin(TAU * notes[n] * 2.0 * tt) * 0.3) * exp(-tt / 0.3)
			s[i] = v * 0.22
		return _wav(s)

	# "Wah wah wahhh": three sagging square-ish notes.
	static func _lose() -> AudioStreamWAV:
		var s := _buffer(1.1)
		var phase := 0.0
		var low := 0.0
		var notes := [[0.0, 0.26, 311.0], [0.28, 0.26, 293.7], [0.56, 0.54, 277.2]]
		for i in s.size():
			var t := float(i) / RATE
			var v := 0.0
			for n in notes:
				var tt: float = t - n[0]
				if tt > 0.0 and tt < n[1]:
					var f: float = n[2] * (1.0 - 0.06 * tt / n[1]) * (1.0 + sin(TAU * 6.0 * tt) * 0.012)
					phase += f / RATE
					var sq := 1.0 if fmod(phase, 1.0) < 0.4 else -1.0
					v = sq * sin(PI * tt / n[1])
			low += (v - low) * 0.12
			s[i] = low * 0.35
		return _wav(s)
