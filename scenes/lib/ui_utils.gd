class_name UiUtils
extends Object

## Small UI helpers shared across screens.

## Insert N hair spaces (U+200A) between every character to approximate
## CSS letter-spacing. Cheap and reads correctly in Cyrillic.
static func letterspaced(s: String, hair_spaces: int) -> String:
    if hair_spaces <= 0:
        return s
    var pad := ""
    for i in hair_spaces:
        pad += " "
    var out := ""
    var first := true
    for ch in s:
        if not first:
            out += pad
        out += ch
        first = false
    return out

## Shrink a Label's font size in 2pt steps until its text fits within
## `max_width`. Stops at `min_size`. Use after setting `.text`.
static func fit_label_width(label: Label, font: Font, max_size: int, min_size: int, max_width: float) -> void:
    var sz: int = max_size
    while sz > min_size:
        var w: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
        if w <= max_width:
            break
        sz -= 2
    label.add_theme_font_size_override("font_size", sz)
