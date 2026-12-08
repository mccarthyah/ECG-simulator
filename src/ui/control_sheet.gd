class_name ControlSheet
extends Control
## Modal "Control panel" sheet. Replaces the permanent right-hand rail so the
## monitor gets the full width (and small screens aren't squeezed). Mirrors the
## HelpOverlay pattern: a dimming backdrop that dismisses on tap/click, with
## the panel anchored right on wide screens and full-screen on narrow screens.

signal closed
signal credits_requested

const WIDE_BREAKPOINT := 900.0
const WIDE_WIDTH := 520.0

var sim: SimState

var _panel: PanelContainer
var _content: ControlPanel
var _close_button: Button


func _init(state: SimState) -> void:
	sim = state


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	get_viewport().size_changed.connect(_relayout)
	_relayout()
	visible = false


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	# Tapping the backdrop dismisses the sheet (important on touch).
	dim.gui_input.connect(_on_dim_input)
	add_child(dim)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = ClinicalTheme.PANEL_BG
	sb.border_color = ClinicalTheme.BORDER2
	sb.border_width_left = 1
	sb.content_margin_left = 0.0
	sb.content_margin_right = 0.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	_panel.add_child(column)

	# Sheet header: big, thumb-friendly close affordance.
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_theme_constant_override("separation", 12)
	var title := Widgets.label("CONTROLS", 23, ClinicalTheme.TEXT)
	title.add_theme_font_override("font", ClinicalTheme.FONT_SEMIBOLD)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_close_button = Button.new()
	_close_button.text = "✕ Done"
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.custom_minimum_size = Vector2(124, 56)
	_close_button.tooltip_text = "Close the controls (Esc or C)"
	_close_button.add_theme_font_size_override("font_size", 19)
	_close_button.pressed.connect(close)
	top.add_child(_close_button)
	margin.add_child(top)
	column.add_child(margin)
	column.add_child(_hline())

	_content = ControlPanel.new()
	_content.setup(sim)
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.credits_requested.connect(func() -> void: credits_requested.emit())
	column.add_child(_content)


func _hline() -> Control:
	var line := ColorRect.new()
	line.color = ClinicalTheme.BORDER
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


## Anchor the sheet: full-screen below WIDE_BREAKPOINT, right-docked otherwise.
func _relayout() -> void:
	if _panel == null:
		return
	var vp := get_viewport_rect().size
	if vp.x < WIDE_BREAKPOINT:
		_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		_panel.offset_left = 0.0
		_panel.offset_right = 0.0
		_panel.offset_top = 0.0
		_panel.offset_bottom = 0.0
	else:
		_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
		_panel.offset_left = -minf(WIDE_WIDTH, vp.x * 0.5)
		_panel.offset_right = 0.0
		_panel.offset_top = 0.0
		_panel.offset_bottom = vp.y


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		close()
	elif event is InputEventScreenTouch and event.pressed:
		close()


func open() -> void:
	visible = true
	_relayout()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func is_open() -> bool:
	return visible
