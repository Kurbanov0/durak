extends Control

var _res_option: OptionButton
var _mode_option: OptionButton

func _ready() -> void:
    var title := Label.new()
    title.text = "Настройки"
    title.add_theme_font_size_override("font_size", 56)
    title.add_theme_color_override("font_color", Color.WHITE)
    title.anchor_left = 0.5
    title.anchor_top = 0.1
    title.anchor_right = 0.5
    title.offset_left = -200
    title.offset_right = 200
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    add_child(title)

    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 24)
    vbox.anchor_left = 0.5
    vbox.anchor_top = 0.5
    vbox.anchor_right = 0.5
    vbox.anchor_bottom = 0.5
    vbox.offset_left = -260
    vbox.offset_right = 260
    vbox.offset_top = -160
    vbox.offset_bottom = 160
    add_child(vbox)

    # Resolution row
    var res_row := _row(vbox, "Разрешение:")
    _res_option = OptionButton.new()
    _res_option.custom_minimum_size = Vector2(260, 44)
    _res_option.add_theme_font_size_override("font_size", 20)
    for r in SettingsManager.RESOLUTIONS:
        _res_option.add_item("%d × %d" % [r.x, r.y])
    var cur_idx := SettingsManager.RESOLUTIONS.find(SettingsManager.resolution)
    if cur_idx < 0:
        cur_idx = 0
    _res_option.select(cur_idx)
    _res_option.item_selected.connect(_on_res_selected)
    res_row.add_child(_res_option)

    # Window mode row
    var mode_row := _row(vbox, "Режим экрана:")
    _mode_option = OptionButton.new()
    _mode_option.custom_minimum_size = Vector2(260, 44)
    _mode_option.add_theme_font_size_override("font_size", 20)
    var cur_mode_idx := 0
    for i in SettingsManager.MODES.size():
        var m: Dictionary = SettingsManager.MODES[i]
        _mode_option.add_item(m["name"])
        if int(m["id"]) == SettingsManager.window_mode:
            cur_mode_idx = i
    _mode_option.select(cur_mode_idx)
    _mode_option.item_selected.connect(_on_mode_selected)
    mode_row.add_child(_mode_option)

    # Back button
    var back := Button.new()
    back.text = "Назад"
    back.custom_minimum_size = Vector2(220, 50)
    back.add_theme_font_size_override("font_size", 22)
    back.pressed.connect(_on_back)
    vbox.add_child(back)

func _row(parent: Control, label_text: String) -> HBoxContainer:
    var h := HBoxContainer.new()
    h.add_theme_constant_override("separation", 24)
    h.alignment = BoxContainer.ALIGNMENT_CENTER
    var l := Label.new()
    l.text = label_text
    l.custom_minimum_size = Vector2(220, 44)
    l.add_theme_font_size_override("font_size", 22)
    l.add_theme_color_override("font_color", Color.WHITE)
    l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    h.add_child(l)
    parent.add_child(h)
    return h

func _on_res_selected(idx: int) -> void:
    SettingsManager.resolution = SettingsManager.RESOLUTIONS[idx]
    SettingsManager.save_settings()
    SettingsManager.apply()

func _on_mode_selected(idx: int) -> void:
    var m: Dictionary = SettingsManager.MODES[idx]
    SettingsManager.window_mode = int(m["id"])
    SettingsManager.save_settings()
    SettingsManager.apply()

func _on_back() -> void:
    get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
