@tool
class_name ScratchCircle extends Node2D
const CARD_FRAME = preload("res://Scenes/UI/card_frame.tscn")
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
@export var mask_resolution: int = 96  # low-res paintable mask, kept cheap on purpose
@export var bad_prize_to_lose: int = 3
@export var good_prize_to_win: int = 3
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
var label: Label  # the WINNER / NO LUCK stamp
var next_level_button: Button
var restart_level_button: Button

var shoots_used: int = 0
var mask_image: Image
var mask_texture: ImageTexture

var prize_found: Dictionary[int,int] = {}
var bad_prizes_found: int = 0

var lost: bool = false
var ended: bool = false  # win or lose already happened — stops double payouts
var prize_amount_node: PrizeAmount  # the hidden $ badge, if this level has one

func _ready() -> void:
	_update_background_texture()
	_update_boundary()
	_update_image_fit()
	# The paintable scratch mask is runtime-only: building it in the editor
	# (via @tool) would bake the generated Image/ImageTexture into the scene
	# file on save. Same for forcing the cover visible.
	if not Engine.is_editor_hint():
		cover_sprite.visible = true
		_setup_scratch_mask()
		_update_boundary()
		player.apply_coin(GlobalVariables.current_coin)
		_setup_card_frame()

	for prize in prizes.get_children():
		if prize is Prize:
			prize.prize_revealed.connect(update_prize_found.bind(prize))
		elif prize is PrizeAmount:
			prize_amount_node = prize
			prize.amount_revealed.connect(_on_prize_amount_revealed)
	# Shuffle the layout, only by turns that map the card onto itself so no
	# prize ends up outside it.
	prizes.rotate(get_shape().random_symmetry_rotation())

func _on_prize_amount_revealed(amount: int) -> void:
	if feedback:
		feedback.on_badge(prize_amount_node, amount)
	check_win()

# A level without a PrizeAmount node pays the card's rolled prize as soon
# as you match 3 (no badge to find).
func _prize_amount_revealed() -> bool:
	return prize_amount_node == null or prize_amount_node.revealed

func update_prize_found(_bad: bool, id: int, prize: Node2D = null) -> void:
	if not _bad:
		if prize_found.has(id):
			prize_found[id] += 1
		else:
			prize_found[id] = 1
	else:
		bad_prizes_found += 1
	if feedback and prize:
		var count: int = bad_prizes_found if _bad else prize_found[id]
		feedback.on_prize(prize, _bad, id, count, bad_prize_to_lose if _bad else good_prize_to_win)
	else:
		card_frame.add_found(id, _bad)
	check_win()
	
func check_win() -> void:
	if ended:
		return
	if bad_prizes_found >= bad_prize_to_lose:
		lose()
		return
	for prize_id in prize_found.keys():
		if prize_found[prize_id] >= good_prize_to_win:
			if _prize_amount_revealed():
				win()
			else:
				card_frame.set_plaque("MATCHED! NOW FIND THE $", Color(0.55, 0.05, 0.08))
			return

# Win / lose take effect at once, but the stamp waits a beat so the last
# prize's reveal (and its flight to the slot) plays out first.
const RESULT_DELAY: float = 0.75

func win() -> void:
	ended = true
	player.can_act = false
	if GlobalVariables.current_card:
		var payout := GlobalVariables.current_prize
		GlobalVariables.add_money(payout)
		next_level_button.text = "+$%d  Back to Shop" % payout
	await get_tree().create_timer(RESULT_DELAY).timeout
	card_frame.show_result(true)
	if feedback:
		feedback.on_result(true)
	next_level_button.show()
	next_level_button.disabled = false

func lose() -> void:
	lost = true
	ended = true
	player.can_act = false
	if GlobalVariables.current_card:
		restart_level_button.text = "Back to Shop"
	await get_tree().create_timer(RESULT_DELAY).timeout
	card_frame.show_result(false)
	if feedback:
		feedback.on_result(false)
	restart_level_button.show()
	restart_level_button.disabled = false

# The full-screen card: art behind the play field, HUD printed on it, and
# the camera fitted so the scratch area fills the card's window.
func _setup_card_frame() -> void:
	card_frame = CARD_FRAME.instantiate()
	add_child(card_frame)
	label = card_frame.stamp
	next_level_button = card_frame.next_button
	restart_level_button = card_frame.restart_button
	next_level_button.pressed.connect(_on_next_level_button_pressed)
	restart_level_button.pressed.connect(_on_restart_level_button_pressed)

	var card := GlobalVariables.current_card
	var title := card_title
	if title.is_empty():
		title = card.display_name if card else name
	var plaque := "WIN UP TO $%d" % card.prize_max if card else "PRACTICE CARD"
	card_frame.setup(card_frame_texture, title, plaque)
	card_frame.build_slots(prizes.get_children(), good_prize_to_win, bad_prize_to_lose)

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
	mask_image = Image.create_empty(mask_resolution, mask_resolution, false, Image.FORMAT_R8)
	mask_image.fill(Color(1, 1, 1, 1))  # fully covered
	# The foil shader reads the mask smoothly and roughens it into torn edges.
	cover_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# Which mask pixels lie on the card, for "how much is scratched".
	_on_card.resize(mask_resolution * mask_resolution)
	_on_card_total = 0
	_scratched_px = 0
	var s := get_shape()
	for y in mask_resolution:
		for x in mask_resolution:
			var local := (Vector2(x, y) + Vector2(0.5, 0.5)) / mask_resolution * curr_radius * 2.0 - Vector2.ONE * curr_radius
			var inside := s.signed_distance(local, curr_radius) < 0.0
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
	var new_px := _stamp_circle(_local_to_mask_px(local_pos), _radius_to_mask_px(brush_radius))
	if new_px > 0:
		mask_texture.update(mask_image)
	if feedback:
		feedback.on_scratch(world_pos, new_px, brush_radius)
	_check_prizes()

func _check_prizes() -> void:
	if not prizes:
		return
	for prize in prizes.get_children():
		if prize.has_method("try_complete_reveal"):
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
			if Vector2(x - center_px.x, y - center_px.y).length_squared() <= r_sq:
				total += 1
				if mask_image.get_pixel(x, y).r < 0.5:
					revealed += 1
	if total == 0:
		return 0.0
	return float(revealed) / float(total)

# Force-reveals a circular area, e.g. a prize's bonus radius once completed.
func reveal_area(local_center: Vector2, radius: float) -> void:
	_stamp_circle(_local_to_mask_px(local_center), _radius_to_mask_px(radius))
	mask_texture.update(mask_image)

func _local_to_mask_px(local_pos: Vector2) -> Vector2:
	var uv: Vector2 = local_pos / (curr_radius * 2.0) + Vector2(0.5, 0.5)
	return uv * mask_resolution

func _radius_to_mask_px(radius: float) -> float:
	return radius / (curr_radius * 2.0) * mask_resolution

# Returns how many on-card mask pixels this scratched off for the first time.
func _stamp_circle(center_px: Vector2, radius_px: float) -> int:
	var min_x := clampi(int(center_px.x - radius_px), 0, mask_resolution - 1)
	var max_x := clampi(int(center_px.x + radius_px), 0, mask_resolution - 1)
	var min_y := clampi(int(center_px.y - radius_px), 0, mask_resolution - 1)
	var max_y := clampi(int(center_px.y + radius_px), 0, mask_resolution - 1)
	var r_sq: float = radius_px * radius_px
	var fresh := 0
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			if Vector2(x - center_px.x, y - center_px.y).length_squared() <= r_sq:
				if mask_image.get_pixel(x, y).r < 0.5:
					continue  # already scratched
				mask_image.set_pixel(x, y, Color(0, 0, 0, 0))  # revealed
				if not _on_card.is_empty() and _on_card[y * mask_resolution + x] == 1:
					fresh += 1
	_scratched_px += fresh
	return fresh


# Bought from the shop → always return there. Run standalone (from the
# editor) → keep the old next-level / restart behavior for quick testing.
func _on_next_level_button_pressed() -> void:
	if GlobalVariables.current_card:
		get_tree().change_scene_to_file(GlobalVariables.SHOP_SCENE)
	elif next_level:
		get_tree().change_scene_to_packed(next_level)

func _on_restart_level_button_pressed() -> void:
	if GlobalVariables.current_card:
		get_tree().change_scene_to_file(GlobalVariables.SHOP_SCENE)
	else:
		get_tree().reload_current_scene()
