extends Object
class_name CharactersData

## Last opponent chosen on the challenge screen. Set by challenge.gd before the
## scene change; read by game.gd to pick win/loss overlays per character.
static var selected_id: String = ""

## Last level chosen on the challenge screen. Empty for characters without a
## per-level structure (only Aurelia for now). Format: matches LEVELS[*].id.
static var selected_level_id: String = ""

## Per-character level lists. If a character has no entry here, the CTA on the
## challenge screen is a single "Бросить вызов" button. Otherwise the CTA is
## replaced with one button per level.
##
## `loss_cutscene` (optional dict): played by game.gd after the player wins.
##   sprite       — path to PNG shown over a black backdrop (VN-style)
##   speaker      — name printed above each dialog line
##   lines        — array of strings, click/space to advance
##   outro_image  — full-screen image shown after the last dialog line
const LEVELS := {
	"aurelia": [
		{"id": "prolog", "label": "Пролог",     "loss_cutscene": null},
		{"id": "lvl1",   "label": "Уровень I",  "loss_cutscene": null},
		{
			"id": "lvl2",
			"label": "Уровень II",
			"loss_cutscene": {
				"sprite": "res://assets/art/aurelia/loss_scene_2/sprite.png",
				"speaker": "Аурелия",
				"lines": ["Похоже, я проиграла.", "Ну что, начнём?"],
				"outro_image": "res://assets/art/aurelia/loss_scene_2/outro.png",
			},
		},
		{"id": "lvl3",   "label": "Уровень III", "loss_cutscene": null},
	],
}

## Roster of selectable opponents. Each entry has a "theme" that swaps the
## entire visual palette + captions on the challenge screen:
##   "noir"  — sultry dark wine + gold on ink. Default.
##   "amber" — warm honey cream + sepia. Used for the "spunitsa" companion.

# Backup of the old wine-and-gold "noir" Arachnia in case we want to restore.
# To revert: swap this dict into ROSTER below.
#   {
#       "id": "arachnia",
#       "name": "АРАХНИЯ",
#       "title": "Тёмная Княгиня",
#       "song": 1,
#       "difficulty": 4,
#       "quote": "Думаешь, у тебя есть шанс?\nПокажи, на что способен...",
#       "portrait": "res://assets/art/arachnia.ogv",
#       "portrait_size": Vector2(768, 1168),
#       "theme": "noir",
#   }

const ROSTER := [
	{
		"id": "arachnia",
		"name": "АРАХНИЯ",
		"title": "Ледяная Княгиня",
		"song": 1,
		"difficulty": 4,
		"quote": "Думаешь, у тебя есть шанс?\nПокажи, на что способен...",
		"portrait": "res://assets/art/arachnia.ogv",
		"portrait_size": Vector2(768, 1168),
		"theme": "frost",
	},
	{
		"id": "aurelia",
		"name": "АУРЕЛИЯ",
		"title": "Янтарная Заря",
		"song": 2,
		"difficulty": 2,
		"quote": "Не бойся меня, путник…\nЯ лишь хочу услышать, как поёт твоё сердце.",
		"portrait": "res://assets/art/aurelia/sprites/aurelia.ogv",
		"portrait_size": Vector2(1920, 1080),  # native video dimensions, used to cover-fit
		"theme": "amber",
	},
]

# Danger / temperament labels per theme.
const DANGER_LABELS := {
	"noir":  ["", "ничтожна", "терпима", "опасна", "смертельна", "мифична"],
	"amber": ["", "застенчива", "учтива", "озорна", "пылка", "томяща"],
	"frost": ["", "ничтожна", "терпима", "опасна", "смертельна", "мифична"],
}

const ROMAN := ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
