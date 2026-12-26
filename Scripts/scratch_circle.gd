@tool
class_name ScratchCircle extends Node2D
## A scratch card in play. Every good symbol revealed adds money to the pot;
## the player can cash out at any time, and three skulls lose it all.
## Revealing every good symbol cashes out automatically.

enum Outcome { CLEARED, CASHED_OUT, BUSTED, TIME_UP }

const CARD_FRAME = preload("res://Scenes/UI/card_frame.tscn")
const PRIZE = preload("res://Scenes/prize.tscn")
const SYMBOL_SIZE := Vector2(1.8, 2.5)  # smallest and largest Prize.size
const SKULL_GLOW := Color(0.7, 0.0, 0.11)
const SYMBOL_RADIUS := 16.0  # px a symbol reaches from its middle at size 1

## The card's outline (Resources/Shapes/). Empty = a circle. The coin rolls
## around this edge and flicks through its center.
@export var shape: CardShape:
	set(value):
		if shape and shape.changed.is_connected(_update_boundary):
			shape.changed.disconnect(_update_boundary)
		shape = value
		if shape:
			shape.changed.connect(_update_boundary)
		_update_boundary()
## The card's size: the radius of the circle its shape fits inside (for a
## circle, just its radius; a square or triangle has its corners on it).
@export var curr_radius: float = 100.0:
	set(value):
		curr_radius = value
		_update_boundary()
@export var max_shoots: int = 5
## Card px per pixel of the scratch mask. Keep it well under the smallest
## coin's brush (about 10), or thin scratches break up.
@export_range(2.0, 12.0, 0.5) var mask_cell: float = 6.0
@export var bad_prize_to_lose: int = 3
## On: the generator fills the card. Off: it keeps the symbols placed by
## hand under Prizes (the tutorial).
@export var generate_contents: bool = true
## The level to generate when no card was bought (run from the editor).
@export var default_level: int = 1
@export_group("Card")
## The printed card around the scratch area (Assets/Cards/Frame*.png).
@export var card_frame_texture: Texture2D
## Name on the card's title ribbon. Empty = the bought card's name.
@export var card_title: String = ""
## Room left around the card's edge inside the window, in screen px, so
## the rolling coin and the edge's bounce stay on the cream.
@export var window_margin: float = 44.0
@export_group("Background")
@export var background_texture: Texture2D:
	set(value):
		background_texture = value
		_update_background_texture()
@export_range(0.0, 20.0, 0.1) var edge_softness: float = 2.0:
	set(value):
		edge_softness = value
		_update_boundary()
@export var next_level: PackedScene

@export_subgroup("Image Fit")
@export var image_offset: Vector2 = Vector2.ZERO:  # pan the artwork within the ticket, in UV units
	set(value):
		image_offset = value
		_update_image_fit()
@export_range(0.05, 10.0, 0.01) var image_zoom: float = 1.0:  # >1 zooms in
	set(value):
		image_zoom = value
		_update_image_fit()
@export_range(-PI, PI, 0.01) var image_rotation: float = 0.0:  # radians
	set(value):
		image_rotation = value
		_update_image_fit()

@onready var background_sprite: Sprite2D = $BackgroundSprite
@onready var cover_sprite: Sprite2D = $CoverSprite
@onready var circle_shape: Line2D = $Line2D
@onready var prizes: Node = $Prizes
@onready var player: Player = $Player
@onready var camera: Camera2D = $Camera2D

# The card the level is printed on, with its HUD. Made at runtime (not in
# the editor) — see _setup_card_frame().
var card_frame: CardFrame
var feedback: ScratchFeedback  # scratch / reveal juice, made with the card frame
var next_level_button: Button
var restart_level_button: Button

var shoots_used: int = 0
var mask_resolution: int = 0  # mask pixels per side, from mask_cell
var mask_image: Image
var mask_texture: ImageTexture

var pot := Pot.new()
var good_left: int = 0  # good symbols still hidden
var bad_prizes_found: int = 0
var skull_seen: bool = false  # any skull revealed, even one Guardian blocked
var payout: int = 0  # what the card paid, once ended

var lost: bool = false
var ended: bool = false  # the card is over — stops double payouts

var counts_for_streak: bool = true  # Hot Streak: this card continues or breaks it
var effects: AbilityEffects  # the player's abilities at work
var find_radius_bonus: float = 0.0  # extra foil good finds clear, as a fraction
var protected_spots: Array[Vector3] = []  # foil that can't be scratched: x, y, radius

func _ready() -> void:
	if not Engine.is_editor_hint():
		_apply_bought_card()
	_update_background_texture()
	_update_boundary()
	_update_image_fit()
	# The paintable scratch mask is runtime-only: building it in the editor
	# (via @tool) would bake the generated Image/ImageTexture into the scene
	# file on save. Same for forcing the cover visible.
	if Engine.is_editor_hint():
		return
	cover_sprite.visible = true
	_setup_scratch_mask()
	_update_boundary()
	player.apply_coin(GlobalVariables.current_coin)
	effects = AbilityEffects.new()
	add_child(effects)
	effects.setup(self, _uses_abilities())
	_setup_card_frame()
	if generate_contents:
		_generate_contents()
	else:
		# Shuffle the layout, only by turns that map the card onto itself so
		# no prize ends up outside it.
		prizes.rotate(get_shape().random_symmetry_rotation())
	for prize in prizes.get_children():
		if prize is Prize:
			prize.prize_revealed.connect(update_prize_found.bind(prize))
			if not prize.bad:
				good_left += 1
	effects.begin()


# One scene serves every bought card: the difficulty brings the art, the shape
# is rolled apart from it.
func _apply_bought_card() -> void:
	var card := GlobalVariables.current_card
	var rolled := GlobalVariables.current_shape
	if not generate_contents or not card or not rolled:
		return
	shape = rolled.shape
	curr_radius = rolled.radius * card.size
	card_frame_texture = card.frame
	background_texture = card.background
	card_title = card.title


# Abilities work on cards bought in a run, not in the tutorial or when a
# level is run on its own.
func _uses_abilities() -> bool:
	return generate_contents and GlobalVariables.run.active and GlobalVariables.current_card != null


# Whether what's in the pot is paid out: not on a level run on its own.
func _pays() -> bool:
	return GlobalVariables.current_card != null


func _content_level() -> int:
	var card := GlobalVariables.current_card
	return GlobalVariables.run.card_level(card) if card else default_level


func _roll_items(level: int, rng: RandomNumberGenerator) -> Array[CardGenerator.Item]:
	return GlobalVariables.CARD_GENERATOR.roll(level, GlobalVariables.current_luck(), rng)


# Fills the card with whatever the generator rolls for its level.
func _generate_contents() -> void:
	var generator := GlobalVariables.CARD_GENERATOR
	var level := _content_level()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var round_card := get_shape() is CircleCardShape
	var made: Array[Prize] = []
	var radii := PackedFloat32Array()
	for item in _roll_items(level, rng):
		var prize: Prize = PRIZE.instantiate()
		prize.size = Vector2.ONE * rng.randf_range(SYMBOL_SIZE.x, SYMBOL_SIZE.y)
		prize.bad = item.is_skull()
		if prize.bad:
			prize.frame = Prize.SKULL_FRAME
			prize.glow_color = SKULL_GLOW
		else:
			prize.type = item.type
			prize.value = item.value
			prize.glow_color = Color.WHITE
		prize.movement = generator.roll_movement(level, round_card, rng)
		var reach := 0.0
		if prize.movement and prize.movement.type != MovementBehavior.Type.CIRCLE:
			reach = prize.movement.distance
		made.append(prize)
		radii.append(SYMBOL_RADIUS * prize.size.x + reach)
	effects.prepare(made)
	var spots := CardLayout.place(get_shape(), curr_radius, radii, rng)
	for i in made.size():
		made[i].position = spots[i]  # before add_child: movement starts from here
		prizes.add_child(made[i])


func update_prize_found(_bad: bool, id: int, prize: Prize) -> void:
	if ended:
		return
	if _bad:
		skull_seen = true
	if _bad and effects.blocks_skull(prize):
		return
	var before := pot.multiplier()
	if _bad:
		bad_prizes_found += 1
		effects.on_skull()
	else:
		prize.value = effects.find_value(prize)
		pot.add(id, prize.value, prize.wild)
		good_left -= 1
	card_frame.set_cash_out(pot)
	feedback.on_prize(prize, bad_prizes_found if _bad else pot.count_of(id), bad_prize_to_lose, pot.multiplier() if pot.multiplier() > before else 0)
	if not _bad:
		effects.on_good_find(prize)
	if bad_prizes_found >= bad_prize_to_lose:
		_finish(Outcome.BUSTED)
	elif good_left <= 0:
		_finish(Outcome.CLEARED)


## Stops here and takes what's in the pot. Allowed at any time.
func cash_out() -> void:
	if not ended:
		_finish(Outcome.CASHED_OUT)


# The outcome takes effect at once, but the stamp waits a beat so the last
# reveal and its coins' flight to the pot play out first.
const RESULT_DELAY: float = 1.3

func _finish(outcome: Outcome) -> void:
	ended = true
	player.can_act = false
	card_frame.hide_cash_out()
	lost = outcome == Outcome.BUSTED
	payout = 0 if lost else pot.total()
	effects.finish(outcome == Outcome.CLEARED)
	if _pays():
		GlobalVariables.add_money(payout)
	if lost:
		feedback.on_bust()
	await get_tree().create_timer(RESULT_DELAY).timeout
	card_frame.show_result(outcome, payout)
	feedback.on_result(payout > 0)
	var button := restart_level_button if lost else next_level_button
	if _pays():
		button.text = "Continue" if payout == 0 else "+$%d  Continue" % payout
	button.show()
	button.disabled = false
	ButtonFx.attract(button)

# Colored foil with its own stamped pattern (`pattern` in scratch_cover.gdshader).
func _tint_foil(color: Color, amount: float, pattern: int) -> void:
	# A copy: the scene's material is shared with the next card opened.
	var foil := cover_sprite.material.duplicate() as ShaderMaterial
	var silver: Color = foil.get_shader_parameter("cover_color")
	foil.set_shader_parameter("cover_color", silver.lerp(color.darkened(0.2), amount))
	foil.set_shader_parameter("pattern", pattern)
	cover_sprite.material = foil
	feedback.shavings_tint = Color.WHITE.lerp(color, amount)


# The full-screen card: art behind the play field, HUD printed on it, and
# the camera fitted so the scratch area fills the card's window.
func _setup_card_frame() -> void:
	card_frame = CARD_FRAME.instantiate()
	add_child(card_frame)
	next_level_button = card_frame.next_button
	restart_level_button = card_frame.restart_button
	next_level_button.pressed.connect(_on_next_level_button_pressed)
	restart_level_button.pressed.connect(_on_restart_level_button_pressed)

	var card := GlobalVariables.current_card
	var title := card_title
	if title.is_empty():
		title = card.display_name if card else name
	card_frame.setup(card_frame_texture, title)
	card_frame.build_slots(GlobalVariables.CARD_GENERATOR.prize_types, bad_prize_to_lose)
	card_frame.set_cash_out(pot)
	card_frame.cash_out_button.pressed.connect(cash_out)

	var bounds := _card_bounds()
	CardFrame.fit_camera(camera, Vector2.ZERO, bounds, window_margin / _fit_zoom(bounds))

	feedback = ScratchFeedback.new()
	add_child(feedback)
	feedback.setup(self)


# The card's outline extent in local px (shapes aren't always centered).
func _card_bounds() -> Rect2:
	var pts := get_shape().outline_points(curr_radius, 96)
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r


# Zoom the window would need for `bounds` with no margin — used to turn the
# screen-px margin into card px.
func _fit_zoom(bounds: Rect2) -> float:
	var win := CardFrame.WINDOW_RECT.size
	return minf(win.x / bounds.size.x, win.y / bounds.size.y)
	
func _setup_scratch_mask() -> void:
	mask_resolution = ceili(curr_radius * 2.0 / mask_cell)
	mask_image = Image.create_empty(mask_resolution, mask_resolution, false, Image.FORMAT_R8)
	mask_image.fill(Color(1, 1, 1, 1))  # fully covered
	# The foil shader reads the mask smoothly and roughens it into torn edges.
	cover_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# Which mask pixels lie on the card, for "how much is scratched".
	_on_card.resize(mask_resolution * mask_resolution)
	_on_card_total = 0
	_scratched_px = 0
	var outline := get_shape().outline_points(curr_radius, 96)
	for y in mask_resolution:
		for x in mask_resolution:
			var local := (Vector2(x, y) + Vector2(0.5, 0.5)) / mask_resolution * curr_radius * 2.0 - Vector2.ONE * curr_radius
			var inside := Geometry2D.is_point_in_polygon(local, outline)
			_on_card[y * mask_resolution + x] = 1 if inside else 0
			_on_card_total += int(inside)
	mask_texture = ImageTexture.create_from_image(mask_image)
	cover_sprite.texture = mask_texture

func _update_background_texture() -> void:
	if not background_sprite:
		return
	if background_texture:
		background_sprite.texture = background_texture
	if background_sprite.material and background_sprite.texture:
		var bg_mat := background_sprite.material as ShaderMaterial
		bg_mat.set_shader_parameter("texture_size", background_sprite.texture.get_size())
		bg_mat.set_shader_parameter("circle_center", Vector2(0.5, 0.5))

# Keeps the boundary line, background mask and cover sprite in sync with
# curr_radius and shape — runs live in the editor (via @tool) so prizes can be placed
# against the actual ticket bounds without pressing Play.
func _update_boundary() -> void:
	var s := get_shape()
	if circle_shape:
		circle_shape.radius = curr_radius
		circle_shape.set_shape(s)
	if background_sprite and background_sprite.material:
		var bg_mat := background_sprite.material as ShaderMaterial
		s.apply_to_material(bg_mat, curr_radius)
		bg_mat.set_shader_parameter("edge_softness", edge_softness)
	if cover_sprite and cover_sprite.material:
		var cover_mat := cover_sprite.material as ShaderMaterial
		s.apply_to_material(cover_mat, curr_radius)
		cover_mat.set_shader_parameter("card_extent", curr_radius)
	if cover_sprite and mask_texture:
		cover_sprite.scale = Vector2.ONE * (curr_radius * 2.0 / mask_resolution)

static var _default_shape := CircleCardShape.new()

func get_shape() -> CardShape:
	return shape if shape else _default_shape

# How the artwork is framed inside the (fixed) ticket boundary — pan/zoom/rotate.
func _update_image_fit() -> void:
	if not background_sprite or not background_sprite.material:
		return
	var mat := background_sprite.material as ShaderMaterial
	mat.set_shader_parameter("image_offset", image_offset)
	mat.set_shader_parameter("image_zoom", image_zoom)
	mat.set_shader_parameter("image_rotation", image_rotation)

# u = where along the edge the coin hit (CardShape parameter).
func bend_boundary(u: float) -> void:
	circle_shape.bend_at(u)

func can_shoot() -> bool:
	return true
	#return shoots_used < max_shoots

func _on_shoot_started() -> void:
	_last_crossing = to_local(player.global_position)  # scratch from the rim on
	shoots_used += 1

var _on_card := PackedByteArray()  # 1 per mask pixel that lies on the card
var _on_card_total: int = 0
var _scratched_px: int = 0  # of those, how many are scratched off


## Fraction (0..1) of the card's foil scratched off so far.
func scratched_fraction() -> float:
	return float(_scratched_px) / maxf(_on_card_total, 1.0)


func _process(_delta: float) -> void:
	# The foil glints around the coin.
	if not Engine.is_editor_hint() and cover_sprite.material and player:
		(cover_sprite.material as ShaderMaterial).set_shader_parameter("light_pos", to_local(player.global_position))


# Called by the player every physics frame while flying through the center.
func _on_player_crossing(world_pos: Vector2, brush_radius: float) -> void:
	var local_pos: Vector2 = to_local(world_pos)
	var new_px := effects.on_crossing(local_pos, brush_radius)
	var from := local_pos if _last_crossing == Vector2.INF else _last_crossing
	new_px += scratch_path(from, local_pos, brush_radius)
	mask_texture.update(mask_image)
	if feedback:
		feedback.on_scratch(world_pos, new_px * _feedback_scale(), brush_radius)
	_last_crossing = local_pos
	check_prizes(from, local_pos, brush_radius)
	effects.check_twin()


# The scratch feedback is tuned for a mask 96 px across.
func _feedback_scale() -> float:
	return pow(96.0 / mask_resolution, 2.0)


## Scratches everything a coin slides over from `from` to `to` (card px), so
## a small, fast one leaves no gaps between ticks. The caller refreshes the
## mask. Returns how many mask pixels that uncovered.
func scratch_path(from: Vector2, to: Vector2, radius: float) -> int:
	return _stamp(_local_to_mask_px(from), _local_to_mask_px(to), _radius_to_mask_px(radius))


var _last_crossing := Vector2.INF  # card px, where the coin was last tick


## Finds the symbols a coin just slid over, from `from` to `to` (card px).
func check_prizes(from: Vector2, to: Vector2, coin_radius: float) -> void:
	if not prizes or ended:
		return
	for prize in prizes.get_children():
		if effects.ghosting and prize is Prize and prize.bad:
			continue
		if prize is Prize and prize.is_touched(from, to, coin_radius):
			prize.try_complete_reveal(self)

# Fraction (0..1) of the mask that is revealed within `radius` of `local_center`.
func get_revealed_fraction(local_center: Vector2, radius: float) -> float:
	var center_px := _local_to_mask_px(local_center)
	var radius_px := _radius_to_mask_px(radius)
	var min_x := clampi(int(center_px.x - radius_px), 0, mask_resolution - 1)
	var max_x := clampi(int(center_px.x + radius_px), 0, mask_resolution - 1)
	var min_y := clampi(int(center_px.y - radius_px), 0, mask_resolution - 1)
	var max_y := clampi(int(center_px.y + radius_px), 0, mask_resolution - 1)
	var r_sq: float = radius_px * radius_px
	var total := 0
	var revealed := 0
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			if Vector2(x + 0.5 - center_px.x, y + 0.5 - center_px.y).length_squared() <= r_sq:
				total += 1
				if mask_image.get_pixel(x, y).r < 0.5:
					revealed += 1
	if total == 0:
		return 0.0
	return float(revealed) / float(total)

# Force-reveals a circular area, e.g. a prize's bonus radius once completed.
func reveal_area(local_center: Vector2, radius: float) -> void:
	var center_px := _local_to_mask_px(local_center)
	_stamp(center_px, center_px, _radius_to_mask_px(radius))
	mask_texture.update(mask_image)

func _local_to_mask_px(local_pos: Vector2) -> Vector2:
	var uv: Vector2 = local_pos / (curr_radius * 2.0) + Vector2(0.5, 0.5)
	return uv * mask_resolution

func _radius_to_mask_px(radius: float) -> float:
	return radius / (curr_radius * 2.0) * mask_resolution

const EDGE_WIDTH := 12.0  # card px over which a scratch's edge fades in the mask

# Clears a round-ended stroke. The mask keeps a soft edge (0.5 = the edge), so
# the foil shader can place it between mask pixels. Returns how many on-card
# mask pixels this scratched off for the first time.
func _stamp(from_px: Vector2, to_px: Vector2, radius_px: float) -> int:
	if radius_px <= 0.0:
		return 0
	var fade := minf(_radius_to_mask_px(EDGE_WIDTH), radius_px)
	var reach := radius_px + fade / 2.0
	var top_left := from_px.min(to_px) - Vector2.ONE * reach
	var bottom_right := from_px.max(to_px) + Vector2.ONE * reach
	var last := mask_resolution - 1
	var fresh := 0
	for y in range(maxi(floori(top_left.y), 0), mini(floori(bottom_right.y), last) + 1):
		for x in range(maxi(floori(top_left.x), 0), mini(floori(bottom_right.x), last) + 1):
			var at := Vector2(x + 0.5, y + 0.5)
			var distance := at.distance_to(Geometry2D.get_closest_point_to_segment(at, from_px, to_px))
			if distance >= reach:
				continue
			var cover := maxf(0.5 + (distance - radius_px) / fade, 0.0)
			var old := mask_image.get_pixel(x, y).r
			if cover >= old:
				continue
			if not protected_spots.is_empty() and _is_protected(x, y):
				continue
			mask_image.set_pixel(x, y, Color(cover, 0, 0))
			if old >= 0.5 and cover < 0.5 and not _on_card.is_empty() and _on_card[y * mask_resolution + x] == 1:
				fresh += 1
	_scratched_px += fresh
	return fresh


func _is_protected(x: int, y: int) -> bool:
	var at := (Vector2(x, y) + Vector2(0.5, 0.5)) / mask_resolution * curr_radius * 2.0 - Vector2.ONE * curr_radius
	for spot in protected_spots:
		if at.distance_squared_to(Vector2(spot.x, spot.y)) < spot.z * spot.z:
			return true
	return false


# Where a bought card leads: on to the ability tickets, or straight to the
# next round if the player can't buy any and didn't earn a bonus card. The tutorial isn't a round.
func _leave_card() -> void:
	var next := GlobalVariables.SHOP_SCENE
	var run := GlobalVariables.run
	if generate_contents and run.active:
		run.roll_tickets()
		run.bonus_offered = not skull_seen
		if run.bonus_offered or run.ticket_offers.any(func(a: AbilityType) -> bool: return run.can_buy_ability(a, GlobalVariables.money)):
			next = GlobalVariables.ABILITY_SHOP_SCENE
		else:
			run.next_round()
	get_tree().change_scene_to_file(next)


# Bought from the shop → carry on with the run. Run standalone (from the
# editor) → keep the old next-level / restart behavior for quick testing.
func _on_next_level_button_pressed() -> void:
	if GlobalVariables.current_card:
		_leave_card()
	elif next_level:
		get_tree().change_scene_to_packed(next_level)

func _on_restart_level_button_pressed() -> void:
	if GlobalVariables.current_card:
		_leave_card()
	else:
		get_tree().reload_current_scene()
