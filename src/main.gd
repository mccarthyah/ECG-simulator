extends Control
## Application shell: builds the two-column layout (monitor + control rail),
## owns the shared [SimState], drives the simulation clock and routes keyboard
## shortcuts.

const MONITOR_MIN_WIDTH := 620.0

var sim := SimState.new()

var _monitor: EcgMonitor
var _header: HeaderBar
var _panel: ControlPanel
var _lead_bar: LeadBar
var _audio: HeartAudio
var _help: HelpOverlay
var _overlay: CanvasLayer


func _ready() -> void:
	RenderingServer.set_default_clear_color(ClinicalTheme.BG)
	_build()
	set_process(true)


func _build() -> void:
	var background := ColorRect.new()
	background.color = ClinicalTheme.BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	_header = HeaderBar.new()
	_header.setup(sim)
	root.add_child(_header)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	root.add_child(body)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.custom_minimum_size = Vector2(MONITOR_MIN_WIDTH, 0)
	left.add_theme_constant_override("separation", 0)
	body.add_child(left)

	_monitor = EcgMonitor.new()
	_monitor.sim = sim
	_monitor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_monitor.gui_input.connect(_on_monitor_input)
	left.add_child(_monitor)

	_lead_bar = LeadBar.new()
	_lead_bar.setup(sim)
	left.add_child(_lead_bar)

	var rail := MarginContainer.new()
	rail.custom_minimum_size = Vector2(390, 0)
	rail.add_theme_constant_override("margin_left", 1)
	body.add_child(rail)
	_panel = ControlPanel.new()
	_panel.setup(sim)
	rail.add_child(_panel)

	_audio = HeartAudio.new()
	_audio.sim = sim
	add_child(_audio)

	_overlay = CanvasLayer.new()
	add_child(_overlay)
	_help = HelpOverlay.new()
	_help.visible = false
	_overlay.add_child(_help)
	_help.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	sim.advance(delta)


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event as InputEventKey)


func _on_monitor_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mouse := event as InputEventMouseButton
		if mouse.button_index != MOUSE_BUTTON_LEFT:
			return
		var hit := _monitor.overview_hit(_monitor.get_local_mouse_position())
		if hit < 0:
			return
		if sim.selected_lead == hit:
			sim.focus_lead = not sim.focus_lead
		else:
			sim.select_lead(hit)
			sim.focus_lead = true
		accept_event()


func _handle_key(key: InputEventKey) -> void:
	match key.keycode:
		KEY_SPACE:
			sim.set_running(not sim.running)
		KEY_R:
			sim.reset_clock()
		KEY_A:
			sim.focus_lead = not sim.focus_lead
			sim.changed.emit()
		KEY_H:
			_help.visible = not _help.visible
		KEY_P:
			sim.sound_on = not sim.sound_on
			sim.changed.emit()
		KEY_ESCAPE:
			if _help.visible:
				_help.visible = false
			elif sim.focus_lead:
				sim.focus_lead = false
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
			sim.select_lead(key.keycode - KEY_1)
		KEY_0:
			sim.select_lead(9)
		KEY_MINUS:
			sim.select_lead(10)
		KEY_EQUAL:
			sim.select_lead(11)
		_:
			return
	get_viewport().set_input_as_handled()
