class_name AbilityEffects extends Node2D

## What the player's abilities do on a card. Made by ScratchCircle as its
## child; the card calls in at each moment an ability cares about. An
## ability the player doesn't have has power 0, so its effect does nothing.

const MAGNET_REACH := 160.0  # px from the coin at which symbols start to drift
const MAGNET_SPEED := 150.0  # px/sec
const SNOWBALL_MAX := 2.0  # times the coin's own size
const SKULL_FLASH_TIME := 1.8
const GHOST_LOOK := Color(0.6, 0.85, 1.0, 0.55)
const SKULL_MARGIN := 10.0  # px of foil a ghost leaves around a skull
const WILD_GLOW := Color(0.85, 0.45, 1.0)

var card: ScratchCircle
var run: RunState
var enabled: bool = false
## A ghost flick is crossing: skulls can't be revealed.
var ghosting: bool = false

var _finds_in_flick: int = 0
var _found_any: bool = false  # Big Bang only fires on the first find
var _ghosts_left: int = 0
var _rush_left: float = 0.0
var _rush_started: bool = false
var _base_scale: float = 1.0
var _flashes: Dictionary[Sprite2D, Prize] = {}
var _twin: Sprite2D  # Split's second coin
var _twin_last := Vector2.INF  # card px, where it was last tick
var _twin_from: Vector2  # its path this tick
var _twin_radius: float = 0.0  # 0 = it isn't crossing


func setup(p_card: ScratchCircle, p_enabled: bool) -> void:
	card = p_card
	run = GlobalVariables.run
	enabled = p_enabled
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func power(id: StringName) -> float:
	return run.power(id) if enabled else 0.0


# --- Before the card starts ------------------------------------------------

## Changes the rolled symbols before they are placed.
func prepare(symbols: Array[Prize]) -> void:
	var cherry := power(&"cherry_picker")
	var slower := power(&"time_warp")
	var good: Array[Prize] = []
	for prize in symbols:
		if prize.movement:
			prize.movement.speed *= 1.0 - slower
		if not prize.bad:
			good.append(prize)
			if prize.type.display_name == "Cherry":
				prize.value = roundi(prize.value * (1.0 + cherry))
	good.shuffle()
	for prize: Prize in good.slice(0, int(power(&"wild_card"))):
		prize.wild = true
		prize.glow_color = WILD_GLOW


## Everything is on the card and the HUD exists.
func begin() -> void:
	if not enabled:
		return
	card.pot.extra = power(&"hot_streak") * run.streak
	card.find_radius_bonus = power(&"aftershock")
	_ghosts_left = int(power(&"ghost_run"))
	_base_scale = card.player.player_scale
	card.player.launched.connect(_on_launched)
	card.player.landed.connect(_on_landed)
	card.card_frame.show_abilities(run.abilities)
	_flash_skulls(int(power(&"sixth_sense")))


func _flash_skulls(count: int) -> void:
	var skulls := card.prizes.get_children().filter(func(p: Node) -> bool: return p is Prize and p.bad)
	skulls.shuffle()
	for skull: Prize in skulls.slice(0, count):
		var flash := Sprite2D.new()
		flash.texture = CardFrame.icon_for(Prize.SKULL_FRAME)
		flash.scale = skull.scale
		flash.rotation = skull.rotation
		flash.position = skull.position
		flash.modulate = Color(1.6, 0.5, 0.5, 0.0)
		add_child(flash)
		_flashes[flash] = skull
		var tween := flash.create_tween()
		for i in 3:
			tween.tween_property(flash, "modulate:a", 1.0, SKULL_FLASH_TIME / 6.0)
			tween.tween_property(flash, "modulate:a", 0.0, SKULL_FLASH_TIME / 6.0)
		tween.tween_callback(func() -> void:
			_flashes.erase(flash)
			flash.queue_free())


func _process(delta: float) -> void:
	for flash in _flashes:  # stay on top of skulls that move
		if is_instance_valid(_flashes[flash]):
			flash.position = _flashes[flash].position
	if _rush_left > 0.0 and not card.ended:
		_rush_left -= delta
		if _rush_left > 0.0:
			card.card_frame.show_banner("RUSH HOUR  x2   %.1f" % _rush_left)
		else:
			card.card_frame.hide_banner()


# --- Each flick -------------------------------------------------------------

func _on_launched(held: bool) -> void:
	_finds_in_flick = 0
	if not _rush_started:
		_rush_started = true
		_rush_left = power(&"rush_hour")
	if held and _ghosts_left > 0:
		_ghosts_left -= 1
		ghosting = true
		card.player.modulate = GHOST_LOOK
		card.feedback.announce("GHOST RUN!", card.player.global_position, AbilityType.STAT_COLORS[AbilityType.Stat.SPEED])


func _on_landed(_came_back: bool) -> void:
	ghosting = false
	card.player.modulate = Color.WHITE
	_twin_last = Vector2.INF
	if _twin:
		_twin.hide()


## Every tick the coin is crossing, before the foil is scratched. Returns
## how many more mask pixels got scratched.
func on_crossing(coin_pos: Vector2, brush_radius: float) -> int:
	if not enabled:
		return 0
	card.protected_spots = _skull_spots()
	_pull_symbols(coin_pos)
	return _move_twin(coin_pos, brush_radius)


# Foil a ghost flick must leave alone: (x, y, radius) in card px.
func _skull_spots() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	if not ghosting:
		return spots
	for prize: Node in card.prizes.get_children():
		if prize is Prize and prize.bad and not prize.revealed:
			spots.append(Vector3(prize.position.x, prize.position.y, prize.footprint_radius() + SKULL_MARGIN))
	return spots


func _pull_symbols(coin_pos: Vector2) -> void:
	var limit := power(&"magnet") * card.curr_radius
	if limit <= 0.0:
		return
	var step := MAGNET_SPEED * get_physics_process_delta_time()
	for prize: Node in card.prizes.get_children():
		if prize is Prize and not prize.bad and not prize.revealed and prize.pulled < limit:
			var to_coin: Vector2 = coin_pos - prize.position
			if to_coin.length() > MAGNET_REACH or to_coin.length() < step:
				continue
			var move := to_coin.normalized() * minf(step, limit - prize.pulled)
			# Never off the card (the way there can cross a star's notch).
			if card.get_shape().signed_distance(prize.position + move, card.curr_radius) < -prize.footprint_radius():
				prize.pull(move)


# The second coin mirrors the first: as far from the center, turned 90 degrees.
func _move_twin(coin_pos: Vector2, brush_radius: float) -> int:
	var size := power(&"split")
	if size <= 0.0:
		return 0
	var player := card.player
	var center := card.get_shape().center(card.curr_radius)
	var along := (coin_pos - center).dot(player.launch_dir)
	var at := center + player.launch_dir.orthogonal() * along
	if not _twin:
		_twin = Sprite2D.new()
		add_child(_twin)
	_twin.texture = player.sprite.texture
	_twin.hframes = player.sprite.hframes
	_twin.vframes = player.sprite.vframes
	_twin.frame = player.sprite.frame
	_twin.rotation = -player.sprite.rotation
	_twin.scale = Vector2.ONE * Player.COIN_VISUAL_PX * player.player_scale * size / (_twin.texture.get_width() / float(_twin.hframes))
	_twin.position = at
	_twin.modulate = player.modulate
	_twin.visible = card.get_shape().signed_distance(at, card.curr_radius) < 0.0
	var from := at if _twin_last == Vector2.INF else _twin_last
	_twin_last = at
	var radius := brush_radius * size
	_twin_from = from
	_twin_radius = radius
	return card.scratch_path(from, at, radius)


## The second coin finds symbols just like the first.
func check_twin() -> void:
	if _twin_radius > 0.0 and _twin_last != Vector2.INF:
		card.check_prizes(_twin_from, _twin_last, _twin_radius)


# --- Finds --------------------------------------------------------------------

## Guardian: this skull doesn't count.
func blocks_skull(prize: Prize) -> bool:
	if randf() >= power(&"guardian"):
		return false
	card.feedback.announce("GUARDED!", prize.global_position, AbilityType.STAT_COLORS[AbilityType.Stat.LUCK])
	return true


## A skull that counts was found.
func on_skull() -> void:
	card.pot.extra += power(&"death_wish")


## What a good symbol pays, given how it was found.
func find_value(prize: Prize) -> int:
	_finds_in_flick += 1
	var value := float(prize.value)
	if _finds_in_flick > 1:
		value *= 1.0 + power(&"combo")
	if _rush_left > 0.0:
		value *= 2.0
	return ceili(value - 0.001)


func on_good_find(prize: Prize) -> void:
	if not enabled:
		return
	var player := card.player
	player.player_scale = minf(player.player_scale * (1.0 + power(&"snowball")), _base_scale * SNOWBALL_MAX)
	if not _found_any:
		_found_any = true
		var reach := power(&"big_bang") * card.curr_radius
		if reach > 0.0:
			_blast(prize, reach)


func _blast(source: Prize, reach: float) -> void:
	card.feedback.blast(source.global_position, reach)
	for prize: Node in card.prizes.get_children():
		if not prize is Prize or prize.revealed or prize.position.distance_to(source.position) > reach:
			continue
		if prize.bad:
			prize.destroy()
		else:
			_find_blasted.call_deferred(prize)
	card.reveal_area(source.position, reach)


# The blast collects the good symbols it uncovers.
func _find_blasted(prize: Prize) -> void:
	if not card.ended:
		prize.try_complete_reveal(card)


## The card is over.
func finish(cleared: bool) -> void:
	if not enabled:
		return
	card.card_frame.hide_banner()
	if card.counts_for_streak:
		run.streak = run.streak + 1 if cleared and power(&"hot_streak") > 0.0 else 0
