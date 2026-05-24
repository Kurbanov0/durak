extends Control

## Full-screen card UI for the Durak game.
##
## Layout:
##   - Status banner at the top (phase, whose turn, winner).
##   - Opponent's face-down hand row near the top.
##   - Deck stack with the trump card peeking out, on the right side.
##   - Table area in the centre: attack/defend pairs.
##   - Player's hand at the bottom (clickable when it's their turn).
##   - Action buttons (Бито / Беру) on the right side, visible when legal.

const Bridge := preload("res://addons/durak_ai/ai_bridge.gd")
const Cards := preload("res://addons/durak_ai/cards.gd")
const CardView := preload("res://scenes/card.gd")
const Characters := preload("res://scenes/characters_data.gd")

const CARD_SIZE := Vector2(80, 120)
const HAND_SPACING := 28        # how much each successive card overlaps the previous
const TABLE_PAIR_SPACING := 12  # offset of defend card under its attack card

var _bridge: Bridge
var _view: Dictionary = {}
var _loss_overlay: Control                 # final defeat picture
var _loss_overlay_image: TextureRect
var _loss_overlay_shown: bool = false

# Visual-novel cut-scene shown right after defeating Aurelia, before the loss
# picture. Sprite on top, dialogue box at the bottom; click / space advances.
var _vn: Control
var _vn_sprite: TextureRect
var _vn_dialog: Panel
var _vn_text: RichTextLabel
var _vn_speaker: Label
var _vn_lines: Array = []
var _vn_index: int = 0
var _vn_active: bool = false
var _vn_placeholder_mode: bool = false      # "Сцена пока не готова" stub
var _vn_pending_outro: String = ""
var _vn_placeholder_label: Label

# UI references (created in code)
var _status_label: Label
var _new_game_btn: Button
var _opp_hand_container: Control
var _player_hand_container: Control
var _table_container: Control
var _deck_container: Control
var _action_box: VBoxContainer
var _take_btn: Button
var _end_btn: Button

func _ready() -> void:
	_build_ui()
	# Try to connect immediately; if the server isn't up yet, show a message
	# and a Retry button instead of crashing.
	_try_connect()

func _build_ui() -> void:
	# Status at top
	_status_label = Label.new()
	_status_label.anchor_left = 0.0
	_status_label.anchor_top = 0.0
	_status_label.anchor_right = 1.0
	_status_label.offset_top = 12
	_status_label.offset_left = 16
	_status_label.offset_right = -16
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 22)
	_status_label.add_theme_color_override("font_color", Color.WHITE)
	add_child(_status_label)

	# New Game button, top-left
	_new_game_btn = Button.new()
	_new_game_btn.text = "Новая игра"
	_new_game_btn.position = Vector2(16, 12)
	_new_game_btn.custom_minimum_size = Vector2(140, 36)
	_new_game_btn.pressed.connect(_on_new_game)
	add_child(_new_game_btn)

	# Back to main menu, next to New Game
	var menu_btn := Button.new()
	menu_btn.text = "← В меню"
	menu_btn.position = Vector2(168, 12)
	menu_btn.custom_minimum_size = Vector2(120, 36)
	menu_btn.pressed.connect(_on_back_to_menu)
	add_child(menu_btn)

	# Opponent hand row
	_opp_hand_container = Control.new()
	_opp_hand_container.name = "OppHand"
	add_child(_opp_hand_container)

	# Deck + trump card on the right
	_deck_container = Control.new()
	_deck_container.name = "Deck"
	add_child(_deck_container)

	# Table in the centre
	_table_container = Control.new()
	_table_container.name = "Table"
	add_child(_table_container)

	# Player hand row at the bottom
	_player_hand_container = Control.new()
	_player_hand_container.name = "PlayerHand"
	add_child(_player_hand_container)

	# Action buttons on the right
	_action_box = VBoxContainer.new()
	_action_box.add_theme_constant_override("separation", 12)
	add_child(_action_box)

	_take_btn = Button.new()
	_take_btn.text = "Беру"
	_take_btn.custom_minimum_size = Vector2(160, 60)
	_take_btn.add_theme_font_size_override("font_size", 22)
	_take_btn.pressed.connect(_on_take)
	_action_box.add_child(_take_btn)

	_end_btn = Button.new()
	_end_btn.text = "Бито"
	_end_btn.custom_minimum_size = Vector2(160, 60)
	_end_btn.add_theme_font_size_override("font_size", 22)
	_end_btn.pressed.connect(_on_end)
	_action_box.add_child(_end_btn)

	# Loss overlay container — dark backdrop + centered image. Hidden until the
	# chosen opponent is defeated. Added last so it draws on top of everything.
	_loss_overlay = Control.new()
	_loss_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loss_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_loss_overlay.visible = false
	add_child(_loss_overlay)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.02, 0.03, 1.0)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loss_overlay.add_child(backdrop)

	_loss_overlay_image = TextureRect.new()
	_loss_overlay_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loss_overlay_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_loss_overlay_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_loss_overlay_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loss_overlay.add_child(_loss_overlay_image)

	_build_vn_overlay()

	resized.connect(_relayout)
	_relayout()

func _build_vn_overlay() -> void:
	_vn = Control.new()
	_vn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vn.mouse_filter = Control.MOUSE_FILTER_STOP
	_vn.visible = false
	_vn.gui_input.connect(_on_vn_input)
	add_child(_vn)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0, 0, 0, 1)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vn.add_child(backdrop)

	# Sprite area: top 78% of screen, leaving room for the dialog box below.
	_vn_sprite = TextureRect.new()
	_vn_sprite.anchor_left = 0.0
	_vn_sprite.anchor_right = 1.0
	_vn_sprite.anchor_top = 0.0
	_vn_sprite.anchor_bottom = 0.78
	_vn_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vn_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_vn_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vn.add_child(_vn_sprite)

	# Dialog panel anchored to the bottom strip.
	_vn_dialog = Panel.new()
	_vn_dialog.anchor_left = 0.0
	_vn_dialog.anchor_right = 1.0
	_vn_dialog.anchor_top = 1.0
	_vn_dialog.anchor_bottom = 1.0
	_vn_dialog.offset_left = 80
	_vn_dialog.offset_right = -80
	_vn_dialog.offset_top = -220
	_vn_dialog.offset_bottom = -40
	_vn_dialog.add_theme_stylebox_override("panel", _vn_dialog_style())
	_vn.add_child(_vn_dialog)

	_vn_speaker = Label.new()
	_vn_speaker.position = Vector2(28, 14)
	_vn_speaker.text = "Аурелия"
	_vn_speaker.add_theme_font_size_override("font_size", 24)
	_vn_speaker.add_theme_color_override("font_color", Color(0.953, 0.812, 0.486))
	_vn_dialog.add_child(_vn_speaker)

	_vn_text = RichTextLabel.new()
	_vn_text.bbcode_enabled = true
	_vn_text.fit_content = false
	_vn_text.scroll_active = false
	_vn_text.anchor_left = 0.0
	_vn_text.anchor_right = 1.0
	_vn_text.anchor_top = 0.0
	_vn_text.anchor_bottom = 1.0
	_vn_text.offset_left = 28
	_vn_text.offset_right = -28
	_vn_text.offset_top = 56
	_vn_text.offset_bottom = -32
	_vn_text.add_theme_font_size_override("normal_font_size", 28)
	_vn_text.add_theme_color_override("default_color", Color(0.953, 0.890, 0.788))
	_vn_dialog.add_child(_vn_text)

	var hint := Label.new()
	hint.text = "▼  далее"
	hint.anchor_left = 1.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = -120
	hint.offset_right = -16
	hint.offset_top = -30
	hint.offset_bottom = -8
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.690, 0.580, 0.380, 0.7))
	_vn_dialog.add_child(hint)

	# Placeholder label shown for levels whose cutscene hasn't been authored yet.
	# Sprite + dialog are hidden in this mode.
	_vn_placeholder_label = Label.new()
	_vn_placeholder_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vn_placeholder_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vn_placeholder_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vn_placeholder_label.text = "Сцена пока не готова\n\nКликни, чтобы закрыть"
	_vn_placeholder_label.add_theme_font_size_override("font_size", 32)
	_vn_placeholder_label.add_theme_color_override("font_color", Color(0.78, 0.74, 0.62, 0.85))
	_vn_placeholder_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vn_placeholder_label.visible = false
	_vn.add_child(_vn_placeholder_label)

func _vn_dialog_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.04, 0.02, 0.94)
	sb.border_color = Color(0.541, 0.353, 0.122)        # honey-amber gold
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.shadow_color = Color(0.541, 0.353, 0.122, 0.25)
	sb.shadow_size = 18
	return sb

func _relayout() -> void:
	var w: float = size.x
	var h: float = size.y

	# Opponent hand row: top, just below the status.
	_opp_hand_container.position = Vector2(0, 70)
	_opp_hand_container.size = Vector2(w, CARD_SIZE.y)

	# Player hand row: pinned to the bottom.
	_player_hand_container.position = Vector2(0, h - CARD_SIZE.y - 30)
	_player_hand_container.size = Vector2(w, CARD_SIZE.y)

	# Table in the centre.
	_table_container.position = Vector2(0, 70 + CARD_SIZE.y + 40)
	_table_container.size = Vector2(w, h - 2 * (CARD_SIZE.y + 70))

	# Deck on the right, vertically centred.
	var deck_w := 180.0
	_deck_container.position = Vector2(w - deck_w - 20, h * 0.5 - 100)
	_deck_container.size = Vector2(deck_w, 200)

	# Action buttons on the right, below the deck.
	_action_box.position = Vector2(w - 200, h * 0.5 + 120)
	_action_box.size = Vector2(180, 200)

# ------------------------------------------------------------------ #
# Server / state
# ------------------------------------------------------------------ #
func _try_connect() -> void:
	_bridge = Bridge.new()
	var err := _bridge.connect_to_server()
	if err != OK:
		_status_label.text = "Не могу подключиться к Python-серверу. Запусти:\n  uv run python -m durak.serve --ckpt checkpoints/net_final.pt"
		return
	_on_new_game()

func _on_new_game() -> void:
	if _bridge == null or not _bridge.is_connected_to_server():
		_try_connect()
		return
	_loss_overlay.visible = false
	_loss_overlay_shown = false
	_vn.visible = false
	_vn_active = false
	var resp := _bridge.new_game(0, randi() % 1_000_000)
	_handle_response(resp)

func _on_take() -> void:
	_send_action({"type": "TAKE"})

func _on_end() -> void:
	_send_action({"type": "END"})

func _on_card_clicked(card_index: int) -> void:
	_send_action({"type": "PLAY_CARD", "card_index": card_index})

func _on_back_to_menu() -> void:
	if _bridge != null:
		_bridge.close()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _send_action(action: Dictionary) -> void:
	if _bridge == null:
		return
	var resp := _bridge.step(action)
	_handle_response(resp)

func _handle_response(resp: Dictionary) -> void:
	if not resp.get("ok", false):
		_status_label.text = "Ошибка: %s" % resp.get("error", "?")
		return
	_view = resp["view"]
	_render()

# ------------------------------------------------------------------ #
# Rendering
# ------------------------------------------------------------------ #
func _render() -> void:
	_render_status()
	_render_opp_hand()
	_render_player_hand()
	_render_table()
	_render_deck()
	_render_actions()

func _render_status() -> void:
	if _view.is_empty():
		return
	if _view["winner"] != null:
		var msg := ""
		match String(_view["winner"]):
			"me":   msg = "Победа! Соперник — дурак."
			"opp":  msg = "Поражение. Ты дурак."
			"draw": msg = "Ничья."
		_status_label.text = msg
		_maybe_show_loss_overlay(String(_view["winner"]))
		return
	var phase: String = _view["phase"]
	var atk := "ты" if _view["attacker_is_me"] else "соперник"
	var turn := "твой ход" if _view["to_act_is_me"] else "ход соперника..."
	var phase_map := {
		"ATTACK": "Атака",
		"DEFEND": "Защита",
		"THROW_IN": "Подкид",
		"THROW_AT_TAKER": "Подкид при взятии",
	}
	var phase_ru: String = phase_map.get(phase, phase)
	_status_label.text = "%s   |   атакует: %s   |   %s" % [phase_ru, atk, turn]

func _maybe_show_loss_overlay(winner: String) -> void:
	"""Trigger the post-defeat sequence for the selected opponent. Reads the
	current character/level from CharactersData; if no cutscene is configured
	(e.g. levels not yet authored), the overlay stays hidden."""
	if _loss_overlay_shown or _vn_active or winner != "me":
		return
	var cutscene := _resolve_loss_cutscene()
	if cutscene.is_empty():
		return
	_start_loss_cutscene(cutscene)

func _resolve_loss_cutscene() -> Dictionary:
	"""Look up the loss_cutscene config for the chosen character + level.
	Returns {placeholder: true} for levels whose cutscene hasn't been authored
	yet (game.gd then shows a "Сцена пока не готова" stub). Returns {} when
	the character has no level system / nothing to show."""
	var cid := Characters.selected_id
	if cid == "" and Characters.LEVELS.has("aurelia"):
		# Direct game.tscn launches (dev / F2 testing) — default to Aurelia.
		cid = "aurelia"
	var levels: Array = Characters.LEVELS.get(cid, [])
	if levels.is_empty():
		return {}
	var lid := Characters.selected_level_id
	for lv in levels:
		if String(lv.get("id", "")) == lid:
			var cs = lv.get("loss_cutscene")
			if cs != null:
				return cs
			return {"placeholder": true}
	# Level id unknown — treat as placeholder so F2 still gives feedback.
	return {"placeholder": true}

func _start_loss_cutscene(cutscene: Dictionary) -> void:
	if cutscene.get("placeholder", false):
		_show_placeholder_overlay()
		return
	var lines: Array = cutscene.get("lines", [])
	var sprite_path := String(cutscene.get("sprite", ""))
	var speaker := String(cutscene.get("speaker", "Аурелия"))
	_vn_pending_outro = String(cutscene.get("outro_image", ""))

	# Skip the VN portion if there are no lines or no sprite — jump to outro.
	if lines.is_empty() or sprite_path == "":
		_show_outro_image(_vn_pending_outro)
		return
	if ResourceLoader.exists(sprite_path):
		_vn_sprite.texture = load(sprite_path) as Texture2D
	else:
		_vn_sprite.texture = null
	_vn_sprite.visible = true
	_vn_dialog.visible = true
	_vn_placeholder_label.visible = false
	_vn_speaker.text = speaker
	_vn_lines = lines
	_vn_index = 0
	_vn_text.text = String(_vn_lines[0])
	_vn_placeholder_mode = false
	_vn.visible = true
	_vn_active = true

func _show_placeholder_overlay() -> void:
	_vn_sprite.visible = false
	_vn_dialog.visible = false
	_vn_placeholder_label.visible = true
	_vn_placeholder_mode = true
	_vn.visible = true
	_vn_active = true

func _show_outro_image(path: String) -> void:
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	_loss_overlay_image.texture = load(path) as Texture2D
	_loss_overlay.visible = true
	_loss_overlay_shown = true

func _on_vn_input(event: InputEvent) -> void:
	if not _vn_active:
		return
	var advance := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		advance = true
	elif event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_SPACE or event.keycode == KEY_ENTER):
		advance = true
	if not advance:
		return
	if _vn_placeholder_mode:
		_hide_vn_overlay()
	else:
		_advance_vn()
	_vn.accept_event()

func _hide_vn_overlay() -> void:
	_vn.visible = false
	_vn_active = false
	_vn_placeholder_mode = false

func _advance_vn() -> void:
	_vn_index += 1
	if _vn_index >= _vn_lines.size():
		_vn.visible = false
		_vn_active = false
		_show_outro_image(_vn_pending_outro)
		return
	_vn_text.text = String(_vn_lines[_vn_index])

func _unhandled_key_input(event: InputEvent) -> void:
	# F2 — debug: re-run the whole Aurelia post-defeat sequence (VN + picture).
	# Useful while testing because Aurelia is hard to beat for real.
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode != KEY_F2:
		return
	print("[vn] F2 pressed; vn_active=", _vn_active, " loss_shown=", _loss_overlay_shown)
	if _vn_active:
		_hide_vn_overlay()
		return
	if _loss_overlay.visible:
		_loss_overlay.visible = false
		_loss_overlay_shown = false
		return
	var cs := _resolve_loss_cutscene()
	if not cs.is_empty():
		_start_loss_cutscene(cs)

func _clear(container: Control) -> void:
	for c in container.get_children():
		c.queue_free()

func _render_opp_hand() -> void:
	_clear(_opp_hand_container)
	if _view.is_empty():
		return
	var n: int = int(_view["opp_hand_size"])
	var known: Array = _view.get("known_opp_cards", [])
	var total_w: float = CARD_SIZE.x + float(max(0, n - 1)) * HAND_SPACING
	var x0: float = (_opp_hand_container.size.x - total_w) * 0.5
	# Show known cards face-up at the left of the row; rest face-down.
	var face_up_count: int = mini(known.size(), n)
	for i in n:
		var cv := CardView.new()
		if i < face_up_count:
			cv.set_card(int(known[i]))
		else:
			cv.set_card(-1)
		cv.selectable = false
		cv.position = Vector2(x0 + i * HAND_SPACING, 0)
		_opp_hand_container.add_child(cv)

func _render_player_hand() -> void:
	_clear(_player_hand_container)
	if _view.is_empty():
		return
	var hand: Array = _view["my_hand"]
	# Build a quick set of card indices that are legal PLAY_CARD actions right now.
	var playable: Dictionary = {}
	if _view["to_act_is_me"]:
		for a in _view["legal_actions"]:
			if a["type"] == "PLAY_CARD":
				playable[int(a["card_index"])] = true
	var n: int = hand.size()
	var total_w: float = CARD_SIZE.x + float(max(0, n - 1)) * HAND_SPACING
	var x0: float = (_player_hand_container.size.x - total_w) * 0.5
	for i in n:
		var idx := int(hand[i])
		var cv := CardView.new()
		cv.set_card(idx)
		cv.selectable = playable.has(idx)
		cv.position = Vector2(x0 + i * HAND_SPACING, 0)
		if playable.has(idx):
			cv.pressed.connect(_on_card_clicked.bind(idx))
		_player_hand_container.add_child(cv)

func _render_table() -> void:
	_clear(_table_container)
	if _view.is_empty():
		return
	var atks: Array = _view["table_attacks"]
	var dfds: Array = _view["table_defends"]
	if atks.is_empty():
		var lbl := Label.new()
		lbl.text = "(стол пуст)"
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
		lbl.size = _table_container.size
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_table_container.add_child(lbl)
		return
	var pair_w: float = CARD_SIZE.x + 30.0
	var n: int = atks.size()
	var total_w: float = float(n) * pair_w
	var x0: float = (_table_container.size.x - total_w) * 0.5
	var y: float = (_table_container.size.y - CARD_SIZE.y - TABLE_PAIR_SPACING) * 0.5
	for i in n:
		var cv_atk := CardView.new()
		cv_atk.set_card(int(atks[i]))
		cv_atk.selectable = false
		cv_atk.position = Vector2(x0 + i * pair_w, y)
		_table_container.add_child(cv_atk)
		if i < dfds.size() and dfds[i] != null:
			var cv_def := CardView.new()
			cv_def.set_card(int(dfds[i]))
			cv_def.selectable = false
			cv_def.position = Vector2(x0 + i * pair_w + 24, y + TABLE_PAIR_SPACING + 16)
			_table_container.add_child(cv_def)

func _render_deck() -> void:
	_clear(_deck_container)
	if _view.is_empty():
		return
	var deck_size: int = int(_view["deck_size"])
	var trump_card = _view["trump_card"]
	var trump_suit: int = int(_view["trump_suit"])

	# Trump card lying horizontally under the deck stack.
	if trump_card != null:
		var cv_trump := CardView.new()
		cv_trump.set_card(int(trump_card))
		cv_trump.selectable = false
		cv_trump.rotation = PI * 0.5
		cv_trump.position = Vector2(20, 30)
		_deck_container.add_child(cv_trump)

	# Stack of face-down deck cards on top of the trump card.
	if deck_size > 0:
		var cv_back := CardView.new()
		cv_back.set_card(-1)
		cv_back.selectable = false
		cv_back.position = Vector2(60, 0)
		_deck_container.add_child(cv_back)

	var lbl := Label.new()
	lbl.text = "Колода: %d\nКозырь: %s" % [deck_size, Cards.SUIT_GLYPHS[trump_suit]]
	lbl.position = Vector2(0, CARD_SIZE.y + 24)
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	_deck_container.add_child(lbl)

func _render_actions() -> void:
	var can_take := false
	var can_end := false
	if not _view.is_empty() and _view["to_act_is_me"]:
		for a in _view["legal_actions"]:
			if a["type"] == "TAKE":
				can_take = true
			elif a["type"] == "END":
				can_end = true
	_take_btn.visible = can_take
	_end_btn.visible = can_end
