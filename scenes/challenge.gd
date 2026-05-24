extends Control

## "Sacred Gothic" character select.
##
## The screen is designed at 1920×1080 and stretched to fit by the project's
## display settings. Each character carries a `theme` field that controls the
## entire visual palette + shape branching (noir wine vs amber honey).
##
## File responsibilities:
##   themes.gd        — palette constants
##   draw_lib.gd      — diamond / leaf / corner-ornament primitives
##   ui_utils.gd      — letter-spacing + auto-fit label width
##   characters_data  — the roster

const Characters := preload("res://scenes/characters_data.gd")
const Th := preload("res://scenes/lib/themes.gd")
const Draw := preload("res://scenes/lib/draw_lib.gd")
const U  := preload("res://scenes/lib/ui_utils.gd")

# ─── Layout constants ──────────────────────────────────────────────────────
const LEFT_COL_POS  := Vector2(140.0, 156.0)
const LEFT_COL_SIZE := Vector2(880.0, 720.0)
const CARD_POS      := Vector2(1260.0, 180.0)
const CARD_SIZE     := Vector2(500.0, 820.0)
const NAME_FONT_MAX := 132
const NAME_FONT_MIN := 70
const NAME_MAX_W    := 1080.0
const PORTRAIT_NAME_FONT_MAX := 42
const PORTRAIT_NAME_FONT_MIN := 22
const PORTRAIT_NAME_MAX_W    := 480.0
const TRANS_OUT_SEC := 0.18
const TRANS_IN_SEC  := 0.22
const SLIDE_LEFT_DELTA := 80.0
const SLIDE_CARD_DELTA := 40.0

# ─── Injected resources ────────────────────────────────────────────────────
@export var font_caps: FontFile
@export var font_caps_bold: FontFile
@export var font_display: FontFile
@export var font_body: FontFile
@export var font_italic: FontFile
@export var bg_shader_noir: Shader
@export var bg_shader_amber: Shader
@export var bg_shader_frost: Shader

# ─── State ─────────────────────────────────────────────────────────────────
var _idx: int = 0
var _palette: Dictionary = Th.NOIR
var _transitioning: bool = false

# ─── Node refs (set in build, mutated in refresh) ──────────────────────────
var _bg_rect: ColorRect
var _frame_overlay: Control
var _bar_back_btn: Button
var _bar_title_lbl: Label
var _bar_title_lines: Array[ColorRect] = []
var _pagination_box: HBoxContainer
var _pagination_index_lbl: Label
var _left_col: Control                          # animation target (slide + fade)
var _overline_label: Label
var _overline_line: ColorRect
var _name_label: Label
var _title_label: Label
var _title_line: ColorRect
var _danger_caption_lbl: Label
var _danger_pips_box: HBoxContainer
var _danger_label: Label
var _card: Control                              # animation target (slide + fade)
var _portrait_name: Label
var _portrait_underline: ColorRect
var _portrait_frame: Panel
var _portrait_rect: TextureRect
var _portrait_video: VideoStreamPlayer
var _portrait_glow: Control
var _portrait_brackets: Control
var _portrait_vine: Control                     # leaf garland (amber only), outside clip
var _left_arrow: Button
var _right_arrow: Button
var _left_arrow_deco: Control
var _right_arrow_deco: Control
var _cta_btn: Button
var _cta_deco: Control
var _levels_box: VBoxContainer                 # appears for characters with LEVELS
var _selected_level_idx: int = 0               # which level in _levels_box is highlighted
var _level_buttons: Array = []                 # current Button refs for restyle on selection

# ─── Lifecycle ─────────────────────────────────────────────────────────────
func _ready() -> void:
	_build_background()
	_build_frame()
	_build_top_bar()
	_build_left_column()
	_build_champion_card()
	_build_nav_arrows()
	_build_cta()
	_refresh()
	set_process_input(true)

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_LEFT, KEY_A:
			_on_prev()
		KEY_RIGHT, KEY_D:
			_on_next()
		KEY_ESCAPE:
			_on_back()
		KEY_ENTER, KEY_SPACE:
			_on_challenge()

# ─── Build: background + outer frame ───────────────────────────────────────
func _build_background() -> void:
	_bg_rect = ColorRect.new()
	_bg_rect.anchor_right = 1.0
	_bg_rect.anchor_bottom = 1.0
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_rect.material = ShaderMaterial.new()
	add_child(_bg_rect)

func _build_frame() -> void:
	_frame_overlay = Control.new()
	_frame_overlay.anchor_right = 1.0
	_frame_overlay.anchor_bottom = 1.0
	_frame_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_overlay.draw.connect(_draw_frame)
	add_child(_frame_overlay)
	resized.connect(func(): _frame_overlay.queue_redraw())

func _draw_frame() -> void:
	var w: float = _frame_overlay.size.x
	var h: float = _frame_overlay.size.y
	var gold: Color = _palette.gold
	var faint: Color = _palette.gold_faint
	_frame_overlay.draw_rect(Rect2(28, 28, w - 56, h - 56), faint, false, 1.0)
	_frame_overlay.draw_rect(Rect2(36, 36, w - 72, h - 72), Th.alpha(gold, 0.10), false, 1.0)
	for c in _corner_anchors(Vector2(18, 18), Vector2(w - 18, h - 18)):
		Draw.corner_ornament(_frame_overlay, c[0], c[1], gold, _palette.wine)

# ─── Build: top bar ────────────────────────────────────────────────────────
func _build_top_bar() -> void:
	var bar := Control.new()
	bar.position = Vector2(78, 50)
	bar.size = Vector2(1764, 36)
	add_child(bar)

	_bar_back_btn = Button.new()
	_bar_back_btn.text = "← НАЗАД"
	_bar_back_btn.flat = true
	_bar_back_btn.add_theme_font_override("font", font_caps)
	_bar_back_btn.add_theme_font_size_override("font_size", 14)
	_bar_back_btn.custom_minimum_size = Vector2(140, 36)
	_bar_back_btn.pressed.connect(_on_back)
	bar.add_child(_bar_back_btn)

	var center := _make_centered_hbox(bar, 240.0, 18, 6)
	_bar_title_lines.append(_add_hairline(center, 36))
	_bar_title_lbl = _make_label(font_caps, 13)
	_bar_title_lbl.text = U.letterspaced("ВЫБОР СОПЕРНИКА", 4)
	center.add_child(_bar_title_lbl)
	_bar_title_lines.append(_add_hairline(center, 36))

	var right := HBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override("separation", 16)
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.offset_left = -360
	right.position.y = 4
	bar.add_child(right)

	_pagination_box = HBoxContainer.new()
	_pagination_box.add_theme_constant_override("separation", 8)
	right.add_child(_pagination_box)

	_pagination_index_lbl = _make_label(font_caps, 16)
	right.add_child(_pagination_index_lbl)

func _make_centered_hbox(parent: Control, half_width: float, separation: int, y_offset: float) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", separation)
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.offset_left = -half_width
	box.offset_right = half_width
	box.position.y = y_offset
	parent.add_child(box)
	return box

func _add_hairline(parent: Control, length: float) -> ColorRect:
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(length, 1)
	parent.add_child(line)
	return line

# ─── Build: left column (overline / name / title / danger) ─────────────────
func _build_left_column() -> void:
	_left_col = Control.new()
	_left_col.position = LEFT_COL_POS
	_left_col.size = LEFT_COL_SIZE
	add_child(_left_col)

	var vbox := VBoxContainer.new()
	vbox.anchor_right = 1.0
	vbox.anchor_bottom = 1.0
	vbox.add_theme_constant_override("separation", 32)
	_left_col.add_child(vbox)

	# Overline
	var overline_row := HBoxContainer.new()
	overline_row.add_theme_constant_override("separation", 18)
	vbox.add_child(overline_row)
	_overline_label = _make_label(font_caps, 14)
	overline_row.add_child(_overline_label)
	_overline_line = _add_hairline(overline_row, 260)
	_overline_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# Big name
	_name_label = _make_glow_label(font_caps_bold, NAME_FONT_MAX, 24)
	_name_label.clip_text = false
	vbox.add_child(_name_label)

	# Title row
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 24)
	vbox.add_child(title_row)
	_title_label = _make_glow_label(font_display, 50, 12)
	title_row.add_child(_title_label)
	_title_line = _add_hairline(title_row, 280)
	_title_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# Danger row
	var danger_row := HBoxContainer.new()
	danger_row.add_theme_constant_override("separation", 22)
	vbox.add_child(danger_row)
	_danger_caption_lbl = _make_label(font_caps, 14)
	_danger_caption_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	danger_row.add_child(_danger_caption_lbl)
	_danger_pips_box = HBoxContainer.new()
	_danger_pips_box.add_theme_constant_override("separation", 10)
	_danger_pips_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	danger_row.add_child(_danger_pips_box)
	_danger_label = _make_label(font_caps, 14)
	_danger_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	danger_row.add_child(_danger_label)

func _make_label(font: Font, font_size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	return l

func _make_glow_label(font: Font, font_size: int, glow_size: int) -> Label:
	"""Label with a soft outline-glow proxy for the wine shadow."""
	var l := _make_label(font, font_size)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 0)
	l.add_theme_constant_override("shadow_outline_size", glow_size)
	return l

# ─── Build: champion card (right) ──────────────────────────────────────────
func _build_champion_card() -> void:
	_card = Control.new()
	_card.position = CARD_POS
	_card.size = CARD_SIZE
	add_child(_card)

	_portrait_name = _make_glow_label(font_caps_bold, PORTRAIT_NAME_FONT_MAX, 28)
	_portrait_name.position = Vector2(0, -58)
	_portrait_name.size = Vector2(CARD_SIZE.x, 50)
	_portrait_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.add_child(_portrait_name)

	_portrait_underline = ColorRect.new()
	_portrait_underline.size = Vector2(120, 1)
	_portrait_underline.position = Vector2((CARD_SIZE.x - 120) * 0.5, 0)
	_card.add_child(_portrait_underline)

	_portrait_glow = Control.new()
	_portrait_glow.anchor_right = 1.0
	_portrait_glow.anchor_bottom = 1.0
	_portrait_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_glow.show_behind_parent = true
	_portrait_glow.draw.connect(_draw_portrait_glow)
	_card.add_child(_portrait_glow)

	_portrait_frame = Panel.new()
	_portrait_frame.size = CARD_SIZE
	# Clip video / texture content to the frame rect — without this, cover-
	# fitted video that overflows the frame would render past the border.
	_portrait_frame.clip_contents = true
	_card.add_child(_portrait_frame)

	_portrait_rect = TextureRect.new()
	_portrait_rect.size = CARD_SIZE
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait_frame.add_child(_portrait_rect)

	_portrait_video = VideoStreamPlayer.new()
	_portrait_video.autoplay = true
	_portrait_video.loop = true
	_portrait_video.expand = true
	_portrait_video.visible = false
	_portrait_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_frame.add_child(_portrait_video)

	_portrait_brackets = Control.new()
	_portrait_brackets.anchor_right = 1.0
	_portrait_brackets.anchor_bottom = 1.0
	_portrait_brackets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_brackets.draw.connect(_draw_portrait_brackets)
	_portrait_frame.add_child(_portrait_brackets)
	_portrait_frame.resized.connect(func(): _portrait_brackets.queue_redraw())

	# Vine overlay sits outside the clipped frame so leaves can protrude.
	_portrait_vine = Control.new()
	_portrait_vine.position = Vector2.ZERO
	_portrait_vine.size = CARD_SIZE
	_portrait_vine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_vine.draw.connect(_draw_portrait_vine)
	_card.add_child(_portrait_vine)

func _draw_portrait_glow() -> void:
	var cx: float = _portrait_glow.size.x * 0.5
	var cy: float = _portrait_glow.size.y * 0.5
	var wine: Color = _palette.wine
	var peak_alpha: float = 0.07 if _palette.id == "amber" else 0.05
	for i in range(10, 0, -1):
		var a: float = (i / 10.0) * peak_alpha
		_portrait_glow.draw_circle(Vector2(cx, cy), 100.0 + i * 30.0, Th.alpha(wine, a))

func _draw_portrait_brackets() -> void:
	# For amber, the vine overlay handles framing — keep this empty so we don't
	# double up. Noir keeps its angular L-brackets.
	if _palette.id == "amber":
		return
	var w: float = _portrait_brackets.size.x
	var h: float = _portrait_brackets.size.y
	var corners := _corner_anchors(Vector2(-6, -6), Vector2(w + 6, h + 6))
	for c in corners:
		Draw.card_bracket(_portrait_brackets, c[0], c[1], _palette.gold, _palette.wine)

func _draw_portrait_vine() -> void:
	if _palette.id != "amber":
		return
	var rect := Rect2(Vector2.ZERO, CARD_SIZE)
	Draw.leaf_vine(_portrait_vine, rect, _palette.gold, _palette.ember, _palette.wine)

# ─── Build: nav arrows ─────────────────────────────────────────────────────
func _build_nav_arrows() -> void:
	_left_arrow = _make_nav_arrow(true)
	_left_arrow.anchor_top = 0.5
	_left_arrow.offset_left = 40
	_left_arrow.offset_top = -80
	_left_arrow.offset_right = 40 + 80
	_left_arrow.offset_bottom = 80
	_left_arrow.pressed.connect(_on_prev)
	add_child(_left_arrow)

	_right_arrow = _make_nav_arrow(false)
	_right_arrow.anchor_left = 1.0
	_right_arrow.anchor_top = 0.5
	_right_arrow.anchor_right = 1.0
	_right_arrow.offset_left = -120
	_right_arrow.offset_top = -80
	_right_arrow.offset_right = -40
	_right_arrow.offset_bottom = 80
	_right_arrow.pressed.connect(_on_next)
	add_child(_right_arrow)

	var has_multiple := Characters.ROSTER.size() > 1
	_left_arrow.visible = has_multiple
	_right_arrow.visible = has_multiple

func _make_nav_arrow(is_left: bool) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	var empty := StyleBoxEmpty.new()
	for s in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(s, empty)
	var deco := Control.new()
	deco.anchor_right = 1.0
	deco.anchor_bottom = 1.0
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.draw.connect(_draw_nav_arrow.bind(deco, is_left))
	b.add_child(deco)
	b.resized.connect(func(): deco.queue_redraw())
	if is_left:
		_left_arrow_deco = deco
	else:
		_right_arrow_deco = deco
	return b

func _draw_nav_arrow(target: Control, is_left: bool) -> void:
	var w: float = target.size.x
	var h: float = target.size.y
	var cx: float = w * 0.5
	var cy: float = h * 0.5
	var tip_dir: float = -1.0 if is_left else 1.0
	var tip := Vector2(cx + tip_dir * 14, cy)
	var top := Vector2(cx - tip_dir * 14, cy - 30)
	var bot := Vector2(cx - tip_dir * 14, cy + 30)
	target.draw_line(top, tip, _palette.ember, 2.0, true)
	target.draw_line(tip, bot, _palette.ember, 2.0, true)
	target.draw_circle(tip, 3.0, _palette.wine)
	var gx: float = 4.0 if is_left else w - 4.0
	target.draw_line(Vector2(gx, 0), Vector2(gx, h), Th.alpha(_palette.gold, 0.5), 0.8)

# ─── Build: CTA ────────────────────────────────────────────────────────────
func _build_cta() -> void:
	_cta_btn = Button.new()
	_cta_btn.add_theme_font_override("font", font_caps_bold)
	_cta_btn.add_theme_font_size_override("font_size", 22)
	_cta_btn.add_theme_constant_override("shadow_outline_size", 12)
	_cta_btn.custom_minimum_size = Vector2(440, 76)
	_cta_btn.anchor_top = 1.0
	_cta_btn.anchor_bottom = 1.0
	_cta_btn.offset_left = 140
	_cta_btn.offset_right = 140 + 440
	_cta_btn.offset_top = -150
	_cta_btn.offset_bottom = -74
	_cta_btn.pressed.connect(_on_challenge)
	add_child(_cta_btn)

	_cta_deco = Control.new()
	_cta_deco.anchor_right = 1.0
	_cta_deco.anchor_bottom = 1.0
	_cta_deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cta_deco.draw.connect(_draw_cta_decoration)
	_cta_btn.add_child(_cta_deco)
	_cta_btn.resized.connect(func(): _cta_deco.queue_redraw())

	# Levels stack sits above the CTA. Empty for characters without LEVELS.
	# CTA bottom is at viewport_bottom-74, height 76, so its top edge is -150.
	# Stack: 4 buttons × 52 + 3 × 10 gap = 238. Leave ~28px breathing room.
	_levels_box = VBoxContainer.new()
	_levels_box.anchor_top = 1.0
	_levels_box.anchor_bottom = 1.0
	_levels_box.offset_left = 140
	_levels_box.offset_right = 140 + 440
	_levels_box.offset_top = -416
	_levels_box.offset_bottom = -178
	_levels_box.add_theme_constant_override("separation", 10)
	_levels_box.visible = false
	add_child(_levels_box)

func _apply_cta_style() -> void:
	var wine: Color = _palette.wine
	var sb := StyleBoxFlat.new()
	if _palette.id == "amber":
		sb.bg_color = Color(1.0, 0.882, 0.627, 0.55)
		sb.border_color = _palette.gold
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(999)
		sb.shadow_color = Th.alpha(wine, 0.33)
		sb.shadow_size = 18
	else:
		sb.bg_color = Color(0.078, 0.031, 0.039, 0.5)
		sb.border_color = wine
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(0)
		sb.shadow_color = Th.alpha(wine, 0.35)
		sb.shadow_size = 16

	var sb_hover := sb.duplicate() as StyleBoxFlat
	sb_hover.bg_color = Th.alpha(wine, 0.40 if _palette.id == "amber" else 0.20)
	sb_hover.shadow_size = 48 if _palette.id == "amber" else 44
	sb_hover.shadow_color = Th.alpha(wine, 0.66)

	var sb_pressed := sb.duplicate() as StyleBoxFlat
	sb_pressed.bg_color = Th.alpha(wine, 0.55 if _palette.id == "amber" else 0.32)

	_cta_btn.add_theme_stylebox_override("normal", sb)
	_cta_btn.add_theme_stylebox_override("hover", sb_hover)
	_cta_btn.add_theme_stylebox_override("pressed", sb_pressed)

	_cta_btn.add_theme_color_override("font_color", _palette.cream)
	_cta_btn.add_theme_color_override("font_hover_color",
		Color.WHITE if _palette.id == "noir" else _palette.cream)
	_cta_btn.add_theme_color_override("font_pressed_color", _palette.cream)
	_cta_btn.add_theme_color_override("font_shadow_color", Th.alpha(wine, 0.55))

func _draw_cta_decoration() -> void:
	var w: float = _cta_deco.size.x
	var h: float = _cta_deco.size.y
	var wine: Color = _palette.wine
	if _palette.id == "amber":
		var lc := Vector2(-22, h * 0.5)
		var rc := Vector2(w + 22, h * 0.5)
		Draw.leaf(_cta_deco, lc, 14, Th.alpha(_palette.ember, 0.7), true)
		Draw.leaf(_cta_deco, rc, 14, Th.alpha(_palette.ember, 0.7), true)
		_cta_deco.draw_circle(lc + Vector2(-12, 0), 2.5, wine)
		_cta_deco.draw_circle(rc + Vector2(12, 0), 2.5, wine)
	else:
		Draw.diamond(_cta_deco, Vector2(-2, h * 0.5), 6, _palette.ink)
		Draw.diamond(_cta_deco, Vector2(w + 2, h * 0.5), 6, _palette.ink)
		Draw.diamond_outline(_cta_deco, Vector2(-2, h * 0.5), 6, wine)
		Draw.diamond_outline(_cta_deco, Vector2(w + 2, h * 0.5), 6, wine)
		for spec in _corner_anchors(Vector2(-4, -4), Vector2(w + 4, h + 4)):
			var p: Vector2 = spec[0]
			var f: Vector2 = spec[1]
			_cta_deco.draw_line(p, p + Vector2(8, 0) * f, wine, 1.5)
			_cta_deco.draw_line(p, p + Vector2(0, 8) * f, wine, 1.5)

# ─── Refresh (called whenever the selected character changes) ──────────────
func _refresh() -> void:
	var roster: Array = Characters.ROSTER
	if roster.is_empty():
		return
	var entry: Dictionary = roster[_idx]
	_palette = Th.get_theme(String(entry.get("theme", "noir")))

	_apply_background()
	_refresh_top_bar()
	_refresh_left_column(entry)
	_refresh_champion_card(entry)
	_refresh_nav_arrows()
	_refresh_cta()

func _apply_background() -> void:
	var mat: ShaderMaterial = _bg_rect.material
	match _palette.id:
		"amber":
			mat.shader = bg_shader_amber
		"frost":
			mat.shader = bg_shader_frost
		_:
			mat.shader = bg_shader_noir
	_frame_overlay.queue_redraw()

func _refresh_top_bar() -> void:
	_bar_back_btn.add_theme_color_override("font_color", Th.alpha(_palette.paper, 0.85))
	_bar_title_lbl.add_theme_color_override("font_color", _palette.gold)
	for line in _bar_title_lines:
		line.color = Th.alpha(_palette.gold, 0.4)
	_pagination_index_lbl.add_theme_color_override("font_color", _palette.wine)
	_rebuild_pagination()

func _refresh_left_column(entry: Dictionary) -> void:
	var song: int = int(entry.get("song", _idx + 1))
	_overline_label.text = U.letterspaced(
		"%s · ПЕСНЬ %s" % [_palette.opp_caption, Characters.ROMAN[song]], 4
	)
	_overline_label.add_theme_color_override("font_color", Th.alpha(_palette.gold, 0.85))
	_overline_line.color = Th.alpha(_palette.gold, 0.4)

	_name_label.text = String(entry["name"])
	_name_label.add_theme_color_override("font_color", _palette.cream)
	_name_label.add_theme_color_override("font_shadow_color", Th.alpha(_palette.wine, 0.55))
	U.fit_label_width(_name_label, font_caps_bold, NAME_FONT_MAX, NAME_FONT_MIN, NAME_MAX_W)

	_title_label.text = String(entry["title"])
	_title_label.add_theme_color_override("font_color", _palette.ember)
	_title_label.add_theme_color_override("font_shadow_color", Th.alpha(_palette.wine, 0.55))
	_title_line.color = Th.alpha(_palette.wine, 0.65)

	_danger_caption_lbl.text = U.letterspaced(String(_palette.danger_caption), 4)
	_danger_caption_lbl.add_theme_color_override("font_color", Th.alpha(_palette.gold, 0.8))

	var d: int = clampi(int(entry.get("difficulty", 3)), 0, 5)
	var labels: Array = Characters.DANGER_LABELS.get(_palette.id, Characters.DANGER_LABELS["noir"])
	_danger_label.text = U.letterspaced(String(labels[d]), 4) if d > 0 else ""
	_danger_label.add_theme_color_override("font_color", _palette.wine_soft)
	_rebuild_danger_pips(d)

func _refresh_champion_card(entry: Dictionary) -> void:
	_portrait_name.text = U.letterspaced(String(entry["name"]), 8)
	_portrait_name.add_theme_color_override("font_color", _palette.cream)
	_portrait_name.add_theme_color_override("font_shadow_color", Th.alpha(_palette.wine, 0.6))
	U.fit_label_width(_portrait_name, font_caps_bold,
		PORTRAIT_NAME_FONT_MAX, PORTRAIT_NAME_FONT_MIN, PORTRAIT_NAME_MAX_W)
	_portrait_underline.color = Th.alpha(_palette.gold, 0.65)

	_portrait_frame.add_theme_stylebox_override("panel", _portrait_frame_style())
	_portrait_glow.queue_redraw()
	_portrait_brackets.queue_redraw()
	_portrait_vine.queue_redraw()

	var tex_path := String(entry.get("portrait", ""))
	_apply_portrait(tex_path, entry.get("portrait_size", Vector2.ZERO))

func _apply_portrait(path: String, native_size: Vector2) -> void:
	"""Swap between static texture and looping video based on file extension."""
	if path.is_empty() or not ResourceLoader.exists(path):
		_portrait_rect.texture = null
		_portrait_video.stream = null
		_portrait_video.visible = false
		_portrait_rect.visible = true
		return

	var resource: Resource = load(path)
	if resource is VideoStream:
		# Video — cover-fit so it fills the frame without aspect distortion.
		_portrait_rect.visible = false
		_portrait_rect.texture = null
		_portrait_video.visible = true
		_portrait_video.stream = resource
		_layout_video_cover(native_size)
		_portrait_video.play()
	else:
		_portrait_video.visible = false
		_portrait_video.stream = null
		_portrait_rect.visible = true
		_portrait_rect.texture = resource

func _layout_video_cover(native_size: Vector2) -> void:
	"""Position + size the video so it covers CARD_SIZE without distortion
	(matches TextureRect's STRETCH_KEEP_ASPECT_COVERED behaviour)."""
	if native_size.x <= 0 or native_size.y <= 0:
		# Unknown native size — fall back to stretching to the frame.
		_portrait_video.size = CARD_SIZE
		_portrait_video.position = Vector2.ZERO
		return
	var s: float = max(CARD_SIZE.x / native_size.x, CARD_SIZE.y / native_size.y)
	var w: float = native_size.x * s
	var h: float = native_size.y * s
	_portrait_video.size = Vector2(w, h)
	_portrait_video.position = Vector2((CARD_SIZE.x - w) * 0.5, (CARD_SIZE.y - h) * 0.5)

func _portrait_frame_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if _palette.id == "amber":
		sb.bg_color = Color(0.922, 0.831, 0.604)            # #ebd49a panel
		sb.border_color = _palette.gold
		sb.set_border_width_all(2)
		sb.shadow_color = Color(0.290, 0.180, 0.071, 0.4)
	else:
		sb.bg_color = _palette.ink
		sb.border_color = Th.alpha(_palette.gold, 0.4)
		sb.set_border_width_all(1)
		sb.shadow_color = Color(0, 0, 0, 0.75)
	sb.shadow_size = 30
	sb.shadow_offset = Vector2(0, 30)
	return sb

func _refresh_nav_arrows() -> void:
	_left_arrow_deco.queue_redraw()
	_right_arrow_deco.queue_redraw()

func _refresh_cta() -> void:
	var roster: Array = Characters.ROSTER
	var entry: Dictionary = roster[_idx] if _idx < roster.size() else {}
	var char_id: String = String(entry.get("id", ""))
	var levels: Array = Characters.LEVELS.get(char_id, [])

	_cta_btn.visible = true
	_cta_btn.text = U.letterspaced("БРОСИТЬ ВЫЗОВ", 6)
	_apply_cta_style()
	_cta_deco.queue_redraw()

	_levels_box.visible = not levels.is_empty()
	if _levels_box.visible:
		_selected_level_idx = clampi(_selected_level_idx, 0, levels.size() - 1)
		_rebuild_levels_box(levels)

func _rebuild_levels_box(levels: Array) -> void:
	for c in _levels_box.get_children():
		c.queue_free()
	_level_buttons.clear()
	for i in levels.size():
		var level: Dictionary = levels[i]
		var btn := Button.new()
		btn.toggle_mode = true
		btn.button_pressed = (i == _selected_level_idx)
		btn.add_theme_font_override("font", font_caps_bold)
		btn.add_theme_font_size_override("font_size", 18)
		btn.add_theme_constant_override("shadow_outline_size", 10)
		btn.custom_minimum_size = Vector2(440, 52)
		btn.text = U.letterspaced(String(level.get("label", "?")).to_upper(), 4)
		_apply_level_btn_style(btn, i == _selected_level_idx)
		var captured := i
		btn.pressed.connect(func(): _on_pick_level(captured))
		_levels_box.add_child(btn)
		_level_buttons.append(btn)

func _apply_level_btn_style(btn: Button, selected: bool) -> void:
	var wine: Color = _palette.wine
	var sb := StyleBoxFlat.new()
	if selected:
		sb.bg_color = Th.alpha(wine, 0.35)
		sb.border_color = _palette.cream
		sb.set_border_width_all(2)
	else:
		sb.bg_color = Th.alpha(_palette.ink, 0.55)
		sb.border_color = Th.alpha(wine, 0.7)
		sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8

	var sb_hover := sb.duplicate() as StyleBoxFlat
	if not selected:
		sb_hover.bg_color = Th.alpha(wine, 0.22)
		sb_hover.border_color = wine
		sb_hover.set_border_width_all(2)

	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb_hover)
	btn.add_theme_stylebox_override("pressed", sb)
	# Toggle-mode "pressed" stylebox keeps the selected look when the button
	# stays down between clicks.
	btn.add_theme_stylebox_override("focus", sb)
	btn.add_theme_color_override("font_color", _palette.cream)
	btn.add_theme_color_override("font_hover_color", _palette.cream)
	btn.add_theme_color_override("font_pressed_color", _palette.cream)
	btn.add_theme_color_override("font_shadow_color", Th.alpha(wine, 0.55))

func _on_pick_level(idx: int) -> void:
	_selected_level_idx = idx
	# Restyle each button so only the picked one looks lit.
	for i in _level_buttons.size():
		var b: Button = _level_buttons[i]
		b.button_pressed = (i == idx)
		_apply_level_btn_style(b, i == idx)

func _rebuild_danger_pips(filled: int) -> void:
	for c in _danger_pips_box.get_children():
		c.queue_free()
	var theme_id: String = _palette.id
	var wine: Color = _palette.wine
	var ember: Color = _palette.ember
	var gold_dim: Color = Th.alpha(_palette.gold, 0.3)
	for i in 5:
		var pip := Control.new()
		pip.custom_minimum_size = Vector2(20, 20)
		var is_filled := i < filled
		pip.draw.connect(func():
			var ctr := pip.size * 0.5
			if theme_id == "amber":
				if is_filled:
					Draw.leaf(pip, ctr, 9, wine, true)
					Draw.leaf(pip, ctr, 9, Th.alpha(ember, 0.9), false)
				else:
					Draw.leaf(pip, ctr, 9, gold_dim, false)
			else:
				if is_filled:
					Draw.diamond(pip, ctr, 8, wine)
					Draw.diamond_outline(pip, ctr, 8, ember)
				else:
					Draw.diamond_outline(pip, ctr, 8, gold_dim)
		)
		_danger_pips_box.add_child(pip)

func _rebuild_pagination() -> void:
	var total: int = Characters.ROSTER.size()
	for c in _pagination_box.get_children():
		c.queue_free()
	for i in total:
		var dot := ColorRect.new()
		if i == _idx:
			dot.custom_minimum_size = Vector2(22, 1.5)
			dot.color = _palette.wine
		else:
			dot.custom_minimum_size = Vector2(6, 1.5)
			dot.color = Th.alpha(_palette.gold, 0.4)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_pagination_box.add_child(dot)
	_pagination_index_lbl.text = "%02d / %02d" % [_idx + 1, total]

# ─── Navigation + transition ───────────────────────────────────────────────
func _on_prev() -> void:
	if Characters.ROSTER.size() <= 1 or _transitioning:
		return
	_begin_transition(-1)

func _on_next() -> void:
	if Characters.ROSTER.size() <= 1 or _transitioning:
		return
	_begin_transition(1)

func _begin_transition(direction: int) -> void:
	"""Slide + fade between characters. +1 = next, -1 = prev."""
	_transitioning = true
	var n: int = Characters.ROSTER.size()
	var dx_col := -SLIDE_LEFT_DELTA * direction
	var dx_card := -SLIDE_CARD_DELTA * direction

	# Phase 1 — current content recedes.
	var out_tw := create_tween().set_parallel(true)
	_tween_slide_fade(out_tw, _left_col, LEFT_COL_POS.x + dx_col, 0.0, TRANS_OUT_SEC, Tween.EASE_IN)
	_tween_slide_fade(out_tw, _card, CARD_POS.x + dx_card, 0.0, TRANS_OUT_SEC, Tween.EASE_IN)
	await out_tw.finished

	# Mid — swap data + theme while invisible.
	_idx = (_idx + direction + n) % n
	_refresh()

	# Pre-position contents on the OPPOSITE side so they fly in correctly.
	_left_col.position.x = LEFT_COL_POS.x - dx_col
	_card.position.x = CARD_POS.x - dx_card

	# Phase 2 — new content arrives.
	var in_tw := create_tween().set_parallel(true)
	_tween_slide_fade(in_tw, _left_col, LEFT_COL_POS.x, 1.0, TRANS_IN_SEC, Tween.EASE_OUT)
	_tween_slide_fade(in_tw, _card, CARD_POS.x, 1.0, TRANS_IN_SEC, Tween.EASE_OUT)
	await in_tw.finished

	_transitioning = false

func _tween_slide_fade(tw: Tween, node: Control, to_x: float, to_alpha: float,
					   dur: float, ease_kind: int) -> void:
	tw.tween_property(node, "position:x", to_x, dur) \
	  .set_trans(Tween.TRANS_QUAD).set_ease(ease_kind)
	tw.tween_property(node, "modulate:a", to_alpha, dur)

# ─── Scene navigation ──────────────────────────────────────────────────────
func _on_challenge() -> void:
	var roster: Array = Characters.ROSTER
	if roster.is_empty():
		return
	var char_id: String = String(roster[_idx].get("id", ""))
	Characters.selected_id = char_id
	var levels: Array = Characters.LEVELS.get(char_id, [])
	if levels.is_empty():
		Characters.selected_level_id = ""
	else:
		var i := clampi(_selected_level_idx, 0, levels.size() - 1)
		Characters.selected_level_id = String(levels[i].get("id", ""))
	get_tree().change_scene_to_file("res://scenes/game.tscn")

func _on_back() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

# ─── Misc helpers ──────────────────────────────────────────────────────────
func _corner_anchors(top_left: Vector2, bottom_right: Vector2) -> Array:
	"""Return [(anchor, flip)] for each of the four corners of a rect, where
	`flip` is the (±1, ±1) sign vector pointing inward from that corner."""
	return [
		[Vector2(top_left.x,     top_left.y),     Vector2( 1,  1)],
		[Vector2(bottom_right.x, top_left.y),     Vector2(-1,  1)],
		[Vector2(top_left.x,     bottom_right.y), Vector2( 1, -1)],
		[Vector2(bottom_right.x, bottom_right.y), Vector2(-1, -1)],
	]
