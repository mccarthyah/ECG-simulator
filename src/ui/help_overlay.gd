class_name HelpOverlay
extends Control
## Keyboard shortcut cheat-sheet, opened with H.

const ROWS := [
	["Space", "Pause / resume the trace"],
	["C", "Open / close the controls panel"],
	["1 – 9, 0, -, =", "Show lead I … V6 in the strip"],
	["A", "Enlarge the selected lead"],
	["R", "Restart the page (re-flow the trace)"],
	["P", "Heart-sound audio on / off"],
	["H", "Show this help"],
	["I", "About & credits — data sources & licences"],
	["Esc", "Close help / leave enlarged view"],
]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = ClinicalTheme.PANEL_BG
	sb.border_color = ClinicalTheme.BORDER2
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 22.0
	sb.content_margin_right = 22.0
	sb.content_margin_top = 18.0
	sb.content_margin_bottom = 18.0
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var title := Widgets.label("Keyboard shortcuts", 26, ClinicalTheme.TEXT)
	title.add_theme_font_override("font", ClinicalTheme.FONT_SEMIBOLD)
	column.add_child(title)
	for row in ROWS:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		var key := Widgets.label(row[0], 19, ClinicalTheme.ACCENT)
		key.add_theme_font_override("font", ClinicalTheme.FONT_MONO)
		key.custom_minimum_size = Vector2(150, 0)
		line.add_child(key)
		line.add_child(Widgets.label(row[1], 19, ClinicalTheme.TEXT_DIM))
		column.add_child(line)
	column.add_child(Widgets.spacer(4))
	var note := Widgets.label(
		"Educational use only. Not a medical device: do not use for diagnosis.",
		15, ClinicalTheme.WARN)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(note)
