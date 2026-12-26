class_name AbilityList extends GridContainer

## Names of the abilities in play, in their stat's color. Compact = names
## only (on a card); otherwise with what each does on this coin. There is no
## limit to how many the player has, so the text shrinks and splits into
## columns to stay inside its area.

const INK := Color(0.07, 0.05, 0.09)
const PADDING := 18.0  # beside the text on its dark strip
const GAP := 6

var compact: bool = false


func show_abilities(abilities: Array[AbilityType], area: Vector2) -> void:
	for child in get_children():
		child.queue_free()
	var run := GlobalVariables.run
	var names: Array[String] = []
	var full: Array[String] = []
	for ability in abilities:
		names.append(title(ability, run.ability_level(ability)))
		full.append(names[-1] + ":  " + run.describe(ability))
	var font := get_theme_font("font", "Label")
	var gap := 0 if compact else GAP
	var padding := 0.0 if compact else PADDING
	var wrap := not compact
	var texts := full if wrap else names
	var fitted := fit(texts, font, area, 38, 26, 2, gap, padding, true) if wrap else Vector2i.ZERO
	if fitted == Vector2i.ZERO:  # too many to describe
		wrap = false
		texts = names
		fitted = fit(texts, font, area, 32 if compact else 38, 16, 3, gap, padding, false)
	columns = fitted.x
	add_theme_constant_override("h_separation", 12)
	add_theme_constant_override("v_separation", gap)
	for i in abilities.size():
		var label := Label.new()
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.text = texts[i]
		if not compact:
			label.add_theme_stylebox_override("normal", _backing())
			label.custom_minimum_size.x = column_width(area, columns)
		if wrap:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.size_flags_vertical = Control.SIZE_FILL
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", fitted.y)
		label.add_theme_color_override("font_color", abilities[i].color())
		label.add_theme_color_override("font_outline_color", INK)
		label.add_theme_constant_override("outline_size", 10)
		label.add_theme_constant_override("line_spacing", -6)
		add_child(label)


static func column_width(area: Vector2, in_columns: int) -> float:
	return floorf((area.x - 12.0 * (in_columns - 1)) / in_columns)


## The biggest font size at which `texts` fit in `area`, and the fewest
## columns that takes: (columns, font size). Zero if even `smallest` doesn't
## fit, unless the texts can't wrap: those then just use `smallest`.
static func fit(texts: Array[String], font: Font, area: Vector2, biggest: int, smallest: int,
		max_columns: int, gap: int, padding: float, wrap: bool) -> Vector2i:
	for font_size in range(biggest, smallest - 1, -2):
		for in_columns in range(1, max_columns + 1):
			var width := column_width(area, in_columns) - padding * 2.0
			var height := -float(gap)
			var row := 0.0
			var fits := true
			for i in texts.size():
				var needs := font.get_multiline_string_size(texts[i], HORIZONTAL_ALIGNMENT_LEFT, width if wrap else -1.0, font_size)
				fits = fits and needs.x <= width
				row = maxf(row, needs.y + (8.0 if padding > 0.0 else 0.0))
				if i % in_columns == in_columns - 1 or i == texts.size() - 1:
					height += row + gap
					row = 0.0
			if fits and height <= area.y:
				return Vector2i(in_columns, font_size)
	return Vector2i.ZERO if wrap else Vector2i(max_columns, smallest)


# Dark strip that keeps the text readable on the busy stall.
static func _backing() -> PixelBox:
	var box := PixelBox.new()
	box.bg_color = Color(0.1, 0.07, 0.16, 0.88)
	box.border = 0
	box.corner = 3
	box.content_margin_left = PADDING
	box.content_margin_right = PADDING
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box


## "Combo 2".
static func title(ability: AbilityType, level: int) -> String:
	return "%s %d" % [ability.display_name, level]
