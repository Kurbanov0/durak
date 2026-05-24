extends Control

## Main menu — dark rose-red palette.
## Layout: card fan at the top, vertical button panel at the bottom-center.

const Draw := preload("res://scenes/lib/draw_lib.gd")

@export var font_caps: FontFile
@export var font_display: FontFile

# Palette ---------------------------------------------------------------------
const BG_COL        := Color(0.02, 0.02, 0.03)
const ROSE          := Color(0.847, 0.207, 0.357)        # #d83559
const ROSE_BRIGHT   := Color(1.0,   0.282, 0.412)        # #ff486a
const ROSE_DIM      := Color(0.408, 0.067, 0.137)
const TEXT_COL      := Color(0.94,  0.70,  0.74)
const TEXT_DIM      := Color(0.55,  0.40,  0.43)
const PANEL_BG      := Color(0.08,  0.02,  0.04, 0.92)

const BTN_SIZE      := Vector2(240, 60)
const PANEL_PAD     := 22.0

func _ready() -> void:
	# Force-solid black background (overrides the legacy ColorRect from .tscn).
	for child in get_children():
		if child is ColorRect:
			(child as ColorRect).color = BG_COL

	_build_cards()
	_build_diamond()
	_build_menu_panel()

func _build_cards() -> void:
	var cards := TextureRect.new()
	cards.texture = load("res://assets/art/menu_cards.png") as Texture2D
	cards.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cards.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := 720.0
	var h := 400.0
	cards.size = Vector2(w, h)
	cards.anchor_left = 0.5
	cards.anchor_right = 0.5
	cards.anchor_top = 0.0
	cards.anchor_bottom = 0.0
	cards.offset_left = -w * 0.5
	cards.offset_right = w * 0.5
	cards.offset_top = 40.0
	cards.offset_bottom = 40.0 + h
	add_child(cards)

func _build_diamond() -> void:
	var deco := Control.new()
	deco.anchor_left = 0.5
	deco.anchor_right = 0.5
	deco.anchor_top = 0.5
	deco.anchor_bottom = 0.5
	deco.offset_left = -30.0
	deco.offset_right = 30.0
	deco.offset_top = -110.0
	deco.offset_bottom = -80.0
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.draw.connect(func():
		var ctr := Vector2(30, 15)
		Draw.diamond(deco, ctr, 6.0, ROSE)
		Draw.diamond_outline(deco, ctr, 9.0, ROSE_DIM, 1.0)
	)
	add_child(deco)

func _build_menu_panel() -> void:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	var pw := BTN_SIZE.x + PANEL_PAD * 2.0
	var ph := BTN_SIZE.y * 4.0 + PANEL_PAD * 2.0 + 18.0 * 3.0
	panel.offset_left = -pw * 0.5
	panel.offset_right = pw * 0.5
	panel.offset_top = -50.0
	panel.offset_bottom = -50.0 + ph
	add_child(panel)

	var top_diamond := Control.new()
	top_diamond.anchor_left = 0.5
	top_diamond.anchor_right = 0.5
	top_diamond.offset_left = -10.0
	top_diamond.offset_right = 10.0
	top_diamond.offset_top = 6.0
	top_diamond.offset_bottom = 22.0
	top_diamond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_diamond.draw.connect(func():
		Draw.diamond(top_diamond, Vector2(10, 8), 5.0, ROSE_DIM)
	)
	panel.add_child(top_diamond)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	vbox.anchor_left = 0.0
	vbox.anchor_right = 1.0
	vbox.anchor_top = 0.0
	vbox.offset_left = PANEL_PAD
	vbox.offset_right = -PANEL_PAD
	vbox.offset_top = PANEL_PAD + 14.0
	vbox.offset_bottom = ph - PANEL_PAD
	panel.add_child(vbox)

	_add_button(vbox, "Новая игра",  _on_play,      true,  false)
	_add_button(vbox, "Настройки",   _on_settings,  false, false)
	_add_button(vbox, "Коллекция",   _on_gallery,   false, false)
	_add_button(vbox, "Выход",       _on_quit,      false, true)

func _add_button(parent: Control, label: String, cb: Callable, highlighted: bool, dimmed: bool) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = BTN_SIZE
	if font_caps != null:
		btn.add_theme_font_override("font", font_caps)
	btn.add_theme_font_size_override("font_size", 22)
	btn.add_theme_color_override("font_color",          TEXT_DIM if dimmed else TEXT_COL)
	btn.add_theme_color_override("font_hover_color",    TEXT_DIM if dimmed else Color(1, 0.9, 0.92))
	btn.add_theme_color_override("font_pressed_color",  TEXT_DIM if dimmed else TEXT_COL)
	btn.add_theme_color_override("font_focus_color",    TEXT_DIM if dimmed else Color(1, 0.9, 0.92))
	btn.add_theme_stylebox_override("normal",  _btn_style(highlighted, dimmed, false))
	btn.add_theme_stylebox_override("hover",   _btn_style(highlighted, dimmed, true))
	btn.add_theme_stylebox_override("pressed", _btn_style(highlighted, dimmed, true))
	btn.add_theme_stylebox_override("focus",   _btn_style(highlighted, dimmed, true))
	btn.disabled = false
	if highlighted:
		# Leading caret. Keep text padded so the caret doesn't overlap.
		btn.text = "▶  " + label
	btn.pressed.connect(cb)
	parent.add_child(btn)
	return btn

func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = ROSE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(ROSE.r, ROSE.g, ROSE.b, 0.18)
	sb.shadow_size = 24
	return sb

func _btn_style(highlighted: bool, _dimmed: bool, hover: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if highlighted:
		sb.bg_color = Color(0.18, 0.04, 0.07, 1.0) if not hover else Color(0.24, 0.05, 0.09, 1.0)
		sb.border_color = ROSE_BRIGHT
	else:
		sb.bg_color = Color(0.08, 0.02, 0.04, 1.0) if not hover else Color(0.14, 0.03, 0.06, 1.0)
		sb.border_color = ROSE if hover else Color(ROSE.r, ROSE.g, ROSE.b, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

func _on_play() -> void:
	get_tree().change_scene_to_file("res://scenes/challenge.tscn")

func _on_settings() -> void:
	get_tree().change_scene_to_file("res://scenes/settings.tscn")

func _on_gallery() -> void:
	pass  # placeholder

func _on_quit() -> void:
	get_tree().quit()
