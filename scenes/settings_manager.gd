extends Node

## Autoload singleton that persists window settings across launches.
## Saves to user://settings.cfg.

const PATH := "user://settings.cfg"

const RESOLUTIONS := [
    Vector2i(1280, 720),
    Vector2i(1600, 900),
    Vector2i(1920, 1080),
    Vector2i(2560, 1440),
]

# Godot DisplayServer window modes we expose:
# 0 = Windowed, 2 = Maximized, 3 = Fullscreen, 4 = Borderless fullscreen
const MODES := [
    {"id": 0, "name": "Окно"},
    {"id": 2, "name": "Развёрнутое окно"},
    {"id": 4, "name": "Без рамки на весь экран"},
    {"id": 3, "name": "Полноэкранный"},
]

var resolution: Vector2i = Vector2i(1600, 900)
var window_mode: int = 2

func _ready() -> void:
    load_settings()
    apply()

func load_settings() -> void:
    var cfg := ConfigFile.new()
    if cfg.load(PATH) != OK:
        return
    var w: int = cfg.get_value("video", "res_x", resolution.x)
    var h: int = cfg.get_value("video", "res_y", resolution.y)
    resolution = Vector2i(w, h)
    window_mode = cfg.get_value("video", "mode", window_mode)

func save_settings() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("video", "res_x", resolution.x)
    cfg.set_value("video", "res_y", resolution.y)
    cfg.set_value("video", "mode", window_mode)
    cfg.save(PATH)

func apply() -> void:
    # Set window mode first; if we're switching out of fullscreen we then
    # restore the saved windowed resolution.
    DisplayServer.window_set_mode(window_mode)
    if window_mode == DisplayServer.WINDOW_MODE_WINDOWED \
       or window_mode == DisplayServer.WINDOW_MODE_MAXIMIZED:
        DisplayServer.window_set_size(resolution)
