extends Button
class_name CardView

## Visual playing card. Procedurally built — no .tscn, just a Button with a
## custom StyleBoxFlat and a few Labels for rank/suit text.

const Cards := preload("res://addons/durak_ai/cards.gd")

const SIZE := Vector2(80, 120)
const COLORS := [Color.BLACK, Color(0.85, 0.1, 0.1), Color(0.85, 0.1, 0.1), Color.BLACK]
# Index: 0 spades, 1 hearts, 2 diamonds, 3 clubs

var card_index: int = -1   # -1 means face-down
var selectable: bool = false: set = _set_selectable

func _ready() -> void:
	custom_minimum_size = SIZE
	focus_mode = Control.FOCUS_NONE
	_build_style()
	_build_labels()
	_refresh()

func set_card(idx: int) -> void:
	card_index = idx
	_refresh()

func _set_selectable(v: bool) -> void:
	selectable = v
	disabled = not v
	_refresh()

func _build_style() -> void:
	var sb_normal := StyleBoxFlat.new()
	sb_normal.bg_color = Color.WHITE
	sb_normal.border_color = Color(0.2, 0.2, 0.2)
	sb_normal.set_border_width_all(2)
	sb_normal.set_corner_radius_all(6)
	add_theme_stylebox_override("normal", sb_normal)

	var sb_hover := sb_normal.duplicate()
	sb_hover.bg_color = Color(1.0, 0.97, 0.7)
	sb_hover.border_color = Color(0.9, 0.7, 0.0)
	sb_hover.set_border_width_all(3)
	add_theme_stylebox_override("hover", sb_hover)

	var sb_pressed := sb_normal.duplicate()
	sb_pressed.bg_color = Color(0.95, 0.9, 0.5)
	add_theme_stylebox_override("pressed", sb_pressed)

	var sb_disabled := sb_normal.duplicate()
	sb_disabled.bg_color = Color(0.92, 0.92, 0.92)
	add_theme_stylebox_override("disabled", sb_disabled)

	var sb_back := StyleBoxFlat.new()
	sb_back.bg_color = Color(0.15, 0.3, 0.55)
	sb_back.border_color = Color(0.05, 0.1, 0.2)
	sb_back.set_border_width_all(2)
	sb_back.set_corner_radius_all(6)
	set_meta("face_down_style", sb_back)

func _build_labels() -> void:
	# Top-left rank+suit
	var tl := Label.new()
	tl.name = "TL"
	tl.add_theme_font_size_override("font_size", 18)
	tl.position = Vector2(6, 4)
	add_child(tl)
	# Bottom-right rank+suit (rotated)
	var br := Label.new()
	br.name = "BR"
	br.add_theme_font_size_override("font_size", 18)
	br.position = Vector2(SIZE.x - 6, SIZE.y - 4)
	br.rotation = PI
	add_child(br)
	# Big center suit
	var c := Label.new()
	c.name = "C"
	c.add_theme_font_size_override("font_size", 44)
	c.size = SIZE
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(c)

func _refresh() -> void:
	text = ""
	var tl: Label = get_node_or_null("TL")
	var br: Label = get_node_or_null("BR")
	var c: Label = get_node_or_null("C")
	if tl == null:
		return
	if card_index < 0:
		# Face-down
		add_theme_stylebox_override("normal", get_meta("face_down_style"))
		add_theme_stylebox_override("hover", get_meta("face_down_style"))
		add_theme_stylebox_override("disabled", get_meta("face_down_style"))
		tl.text = ""
		br.text = ""
		c.text = ""
		return
	_build_style()  # reset to face-up styles
	var rank: String = Cards.RANKS[Cards.rank_of(card_index)]
	var suit_idx: int = Cards.suit_of(card_index)
	var glyph: String = Cards.SUIT_GLYPHS[suit_idx]
	var col: Color = COLORS[suit_idx]
	var label_text := "%s\n%s" % [rank, glyph]
	tl.text = label_text
	tl.add_theme_color_override("font_color", col)
	br.text = label_text
	br.add_theme_color_override("font_color", col)
	c.text = glyph
	c.add_theme_color_override("font_color", col)
