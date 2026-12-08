class_name ClinicalTheme
extends RefCounted
## Colours, fonts and sizes shared by the hand-built UI. Keeping the palette in
## one place makes the HUD, monitor and control panel agree with the .tres theme.

const BG := Color("0b1220")
const MONITOR_BG := Color("070c12")
const PANEL_BG := Color("0e151f")
const PANEL_BG_ALT := Color("111a26")
const BORDER := Color("1e2b3d")
const BORDER2 := Color("2c3e57")
const TEXT := Color("e8eef6")
const TEXT_DIM := Color("a3b1c6")
const TEXT_FAINT := Color("6b7d97")
const ACCENT := Color("3ddc97")
const ACCENT_DIM := Color("1d7a59")
const CYAN := Color("7dd3fc")
const WARN := Color("fbbf24")
const DANGER := Color("f87171")

const FONT_REGULAR := preload("res://assets/fonts/inter_400.woff")
const FONT_MEDIUM := preload("res://assets/fonts/inter_500.woff")
const FONT_SEMIBOLD := preload("res://assets/fonts/inter_600.woff")
const FONT_BOLD := preload("res://assets/fonts/inter_700.woff")
const FONT_MONO := preload("res://assets/fonts/jetbrains_mono_500.woff")


## Draw a rounded panel background with a 1 px border.
static func panel(ci: CanvasItem, rect: Rect2, bg: Color = PANEL_BG,
		border: Color = BORDER, radius: float = 10.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(int(radius))
	ci.draw_style_box(sb, rect)


static func text(ci: CanvasItem, font: Font, pos: Vector2, value: String,
		font_size: int, color: Color) -> void:
	ci.draw_string(font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
