@tool
class_name PixelBox extends StyleBox

## A panel or button frame drawn as pixel art: hard stepped corners, a dark
## outline, a border lit from the top left, and a solid drop shadow. Use it
## where you would use a StyleBoxFlat. All widths are in art px.

## Local px per art px, matching the art around it: the menus are scaled up
## 1.75x and draw their icons at 2, the cards' full-size art is drawn at 4.
const PIXEL := 4.0
const PIXEL_IN_MENU := 2.0
const MENU_SCALE := 1.4  # scaled up more than this = in a menu, even mid-bounce

@export var bg_color: Color = Color(0.1, 0.07, 0.16, 0.92):
	set(value):
		bg_color = value
		emit_changed()
@export var border_color: Color = Color(0.95, 0.75, 0.35):
	set(value):
		border_color = value
		emit_changed()
@export_range(0, 8) var border: int = 1:
	set(value):
		border = value
		emit_changed()
## Lights the border's top left and shades its bottom right.
@export var bevel: bool = true:
	set(value):
		bevel = value
		emit_changed()
## One art px around the border. Transparent = no outline.
@export var outline_color: Color = Color(0.07, 0.05, 0.09):
	set(value):
		outline_color = value
		emit_changed()
@export_range(0, 32) var corner: int = 3:
	set(value):
		corner = value
		emit_changed()
## How far the shadow reaches below the frame.
@export_range(0, 8) var drop: int = 0:
	set(value):
		drop = value
		emit_changed()
@export var drop_color: Color = Color(0.03, 0.02, 0.05, 0.75):
	set(value):
		drop_color = value
		emit_changed()


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var item := get_current_item_drawn()
	var in_menu := item != null and item.get_global_transform().get_scale().x > MENU_SCALE
	var px := PIXEL_IN_MENU if in_menu else PIXEL
	var box := Rect2(rect.position.round(), rect.size.round())
	if box.size.x < px or box.size.y < px:
		return
	var radius := mini(corner, floori(minf(box.size.x, box.size.y) / px / 2.0))

	if drop > 0:
		_draw_drop(to_canvas_item, box, radius, px)
	if outline_color.a > 0.0:
		_draw_ring(to_canvas_item, box, radius, px, outline_color, outline_color)
		box = box.grow(-px)
		radius = maxi(radius - 1, 0)
	var lit := border_color.lightened(0.4) if bevel else border_color
	var shaded := border_color.darkened(0.35) if bevel else border_color
	for i in border:
		if box.size.x < px * 2.0 or box.size.y < px * 2.0:
			return
		_draw_ring(to_canvas_item, box, radius, px, lit, shaded)
		box = box.grow(-px)
		radius = maxi(radius - 1, 0)
	_draw_fill(to_canvas_item, box, radius, px)


# How many art px row `row` of a corner is cut in by.
static func _cut(radius: int, row: int) -> int:
	if row >= radius:
		return 0
	var up := radius - row - 0.5
	return radius - roundi(sqrt(radius * radius - up * up))


# One art px thick. No two rects overlap, so see-through colors stay even.
func _draw_ring(ci: RID, box: Rect2, radius: int, px: float, lit: Color, shaded: Color) -> void:
	var edge := _cut(radius, 0) * px
	_rect(ci, box.position.x + edge, box.position.y, box.end.x - edge, box.position.y + px, lit)
	_rect(ci, box.position.x + edge, box.end.y - px, box.end.x - edge, box.end.y, shaded)
	var inner := maxi(radius - 1, 0)
	for row in range(1, radius):
		var from := _cut(radius, row) * px
		var to := (_cut(inner, row - 1) + 1) * px
		var top := box.position.y + row * px
		var bottom := box.end.y - row * px
		_rect(ci, box.position.x + from, top, box.position.x + to, top + px, lit)
		_rect(ci, box.end.x - to, top, box.end.x - from, top + px, shaded)
		_rect(ci, box.position.x + from, bottom - px, box.position.x + to, bottom, lit)
		_rect(ci, box.end.x - to, bottom - px, box.end.x - from, bottom, shaded)
	var side := maxi(radius, 1) * px
	_rect(ci, box.position.x, box.position.y + side, box.position.x + px, box.end.y - side, lit)
	_rect(ci, box.end.x - px, box.position.y + side, box.end.x, box.end.y - side, shaded)


func _draw_fill(ci: RID, box: Rect2, radius: int, px: float) -> void:
	for row in radius:
		var cut := _cut(radius, row) * px
		var top := box.position.y + row * px
		var bottom := box.end.y - row * px
		_rect(ci, box.position.x + cut, top, box.end.x - cut, top + px, bg_color)
		_rect(ci, box.position.x + cut, bottom - px, box.end.x - cut, bottom, bg_color)
	_rect(ci, box.position.x, box.position.y + radius * px, box.end.x, box.end.y - radius * px, bg_color)


# Only the part that shows below the frame, in columns that follow its corners.
func _draw_drop(ci: RID, box: Rect2, radius: int, px: float) -> void:
	for column in radius:
		var bottom := box.end.y - _cut(radius, column) * px
		var x := column * px
		_rect(ci, box.position.x + x, bottom, box.position.x + x + px, bottom + drop * px, drop_color)
		_rect(ci, box.end.x - x - px, bottom, box.end.x - x, bottom + drop * px, drop_color)
	_rect(ci, box.position.x + radius * px, box.end.y, box.end.x - radius * px, box.end.y + drop * px, drop_color)


func _rect(ci: RID, x0: float, y0: float, x1: float, y1: float, color: Color) -> void:
	if x1 > x0 and y1 > y0:
		RenderingServer.canvas_item_add_rect(ci, Rect2(x0, y0, x1 - x0, y1 - y0), color)
