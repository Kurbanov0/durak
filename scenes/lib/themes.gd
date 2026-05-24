class_name Themes
extends Object

## Visual themes for the character-select / portrait screens.
##
## Each theme bundles a palette, two text captions that change per character
## type ("СОПЕРНИК" vs "СПУТНИЦА", "ОПАСНОСТЬ" vs "НРАВ"), and an `id` string
## that draw code branches on to swap shapes (diamonds vs leaves, etc.).
##
## To add a new theme: define a new const dict here, append it to `ALL`, then
## set `"theme": "<id>"` on the relevant character in `characters_data.gd`.

const NOIR := {
    "id":             "noir",
    "wine":           Color(0.478, 0.114, 0.173),
    "wine_soft":      Color(0.478, 0.114, 0.173, 0.50),
    "ember":          Color(0.722, 0.267, 0.235),
    "gold":           Color(0.627, 0.529, 0.376),
    "gold_faint":     Color(0.627, 0.529, 0.376, 0.35),
    "paper":          Color(0.847, 0.788, 0.643),
    "cream":          Color(0.925, 0.878, 0.753),
    "ink":            Color(0.020, 0.012, 0.016),
    "opp_caption":    "СОПЕРНИК",
    "danger_caption": "ОПАСНОСТЬ",
}

const AMBER := {
    "id":             "amber",
    "wine":           Color(0.690, 0.439, 0.125),    # honey accent #b07020
    "wine_soft":      Color(0.690, 0.439, 0.125, 0.50),
    "ember":          Color(0.784, 0.471, 0.165),    # rust-amber  #c8782a
    "gold":           Color(0.541, 0.353, 0.122),    # deep amber  #8a5a1f
    "gold_faint":     Color(0.541, 0.353, 0.122, 0.45),
    "paper":          Color(0.353, 0.227, 0.094),    # sepia body  #5a3a18
    "cream":          Color(0.227, 0.145, 0.063),    # deep sepia heading #3a2510
    "ink":            Color(0.953, 0.878, 0.690),    # bg cream    #f3e0b0
    "opp_caption":    "СПУТНИЦА",
    "danger_caption": "НРАВ",
}

const FROST := {
    "id":             "frost",
    "wine":           Color(0.345, 0.561, 0.745),    # ice steel  #587f beat
    "wine_soft":      Color(0.345, 0.561, 0.745, 0.50),
    "ember":          Color(0.580, 0.776, 0.890),    # frozen cyan glow
    "gold":           Color(0.749, 0.812, 0.890),    # platinum
    "gold_faint":     Color(0.749, 0.812, 0.890, 0.30),
    "paper":          Color(0.788, 0.847, 0.910),    # cold paper
    "cream":          Color(0.929, 0.953, 0.984),    # frost-bite white
    "ink":            Color(0.020, 0.031, 0.055),    # midnight ink
    "opp_caption":    "СОПЕРНИК",
    "danger_caption": "ОПАСНОСТЬ",
}

const ALL := {
    "noir":  NOIR,
    "amber": AMBER,
    "frost": FROST,
}

static func get_theme(id: String) -> Dictionary:
    return ALL.get(id, NOIR)

## Multiply a palette color by an alpha override. Convenience for callers
## that want palette.gold but at 60% opacity, etc.
static func alpha(c: Color, a: float) -> Color:
    return Color(c.r, c.g, c.b, a)
