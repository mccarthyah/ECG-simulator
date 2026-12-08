class_name LeadBar
extends PanelContainer
## The row of 12 lead buttons under the monitor, plus the "enlarge" and "reset
## view" toggles. Mirrors the active lead in [SimState].

var sim: SimState

var _buttons: Array[Button] = []
var _focus_button: Button


func setup(state: SimState) -> void:
	sim = state
	_build()
	sim.changed.connect(_sync)
	_sync()


func _build() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = ClinicalTheme.BG
	sb.border_color = ClinicalTheme.BORDER
	sb.border_width_top = 1
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	add_theme_stylebox_override("panel", sb)

	var row := HFlowContainer.new()
	# Wrap instead of clipping on small (phone-sized) screens.
	row.add_theme_constant_override("h_separation", 5)
	row.add_theme_constant_override("v_separation", 6)
	add_child(row)
	row.add_child(Widgets.label("LEADS", 15, ClinicalTheme.TEXT_FAINT))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(4, 0)
	row.add_child(spacer)
	for i in 12:
		var button := Button.new()
		button.text = EcgModel.LEAD_NAMES[i]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(56, 44)
		button.add_theme_font_size_override("font_size", 18)
		var index := i
		button.pressed.connect(func() -> void: sim.select_lead(index))
		row.add_child(button)
		_buttons.append(button)
	var filler := Control.new()
	filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(filler)
	_focus_button = Button.new()
	_focus_button.text = "Enlarge"
	_focus_button.toggle_mode = true
	_focus_button.focus_mode = Control.FOCUS_NONE
	_focus_button.custom_minimum_size = Vector2(116, 44)
	_focus_button.add_theme_font_size_override("font_size", 18)
	_focus_button.tooltip_text = "Show only the selected lead (A)"
	_focus_button.pressed.connect(func() -> void:
		sim.focus_lead = not sim.focus_lead
		sim.changed.emit())
	row.add_child(_focus_button)


func _sync() -> void:
	for i in _buttons.size():
		_buttons[i].set_pressed_no_signal(i == sim.selected_lead)
	_focus_button.set_pressed_no_signal(sim.focus_lead)
