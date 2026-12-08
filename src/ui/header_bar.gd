class_name HeaderBar
extends PanelContainer
## Top bar: identity, live vitals derived from the model, transport controls and
## toggles. Vitals are refreshed every frame from [EcgModel], so the numbers
## always describe the trace that is playing.

signal controls_requested

var sim: SimState

var _hr_label: Label
var _qtc_label: Label
var _pr_label: Label
var _rhythm_label: Label
var _play_button: Button
var _sound_button: Button
var _controls_button: Button
var _beat: BeatDot


class BeatDot extends Control:
	var sim_ref: SimState

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var pulse := 0.0
		if sim_ref != null and sim_ref.active_example == null \
				and sim_ref.model.has_ventricular_beats():
			var peaks := EcgSynth.build_timeline(sim_ref.model, sim_ref.sim_time, 0.1, 0.1)
			var last := EcgSynth.last_beat(peaks, sim_ref.sim_time)
			if last > -INF:
				pulse = maxf(0.0, 1.0 - (sim_ref.sim_time - last) * 3.2)
		var c := size * 0.5
		var radius := minf(size.x, size.y) * 0.22
		draw_circle(c, radius + 7.0 * pulse, Color(0.24, 0.86, 0.59, 0.14 * pulse))
		draw_circle(c, radius, Color(0.24, 0.86, 0.59, 0.45 + 0.55 * pulse))


func setup(state: SimState) -> void:
	sim = state
	_build()
	sim.changed.connect(_sync_labels)
	_sync_labels()


func _build() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = ClinicalTheme.BG
	sb.border_color = ClinicalTheme.BORDER
	sb.border_width_bottom = 1
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	add_theme_stylebox_override("panel", sb)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(bar)

	# Identity.
	var brand := VBoxContainer.new()
	brand.add_theme_constant_override("separation", 0)
	var title := Widgets.label("ECG SIMULATOR", 25, ClinicalTheme.TEXT)
	title.add_theme_font_override("font", ClinicalTheme.FONT_BOLD)
	brand.add_child(title)
	brand.add_child(Widgets.label("12-lead · educational", 16, ClinicalTheme.TEXT_FAINT))
	bar.add_child(brand)

	bar.add_child(_divider())

	_beat = BeatDot.new()
	_beat.sim_ref = sim
	_beat.custom_minimum_size = Vector2(40, 40)
	_beat.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(_beat)
	var rhythm_box := VBoxContainer.new()
	rhythm_box.add_theme_constant_override("separation", 0)
	rhythm_box.add_child(Widgets.label("RHYTHM", 12, ClinicalTheme.TEXT_FAINT))
	_rhythm_label = Widgets.label("Normal sinus rhythm", 22, ClinicalTheme.TEXT)
	_rhythm_label.add_theme_font_override("font", ClinicalTheme.FONT_SEMIBOLD)
	rhythm_box.add_child(_rhythm_label)
	bar.add_child(rhythm_box)

	bar.add_child(_divider())

	_hr_label = _vital(bar, "HEART RATE", "72", "bpm", 38)
	_qtc_label = _vital(bar, "QTc", "440", "ms", 30)
	_pr_label = _vital(bar, "PR", "160", "ms", 30)

	var filler := Control.new()
	filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(filler)

	_play_button = Button.new()
	_play_button.text = "Pause"
	_play_button.custom_minimum_size = Vector2(116, 48)
	_play_button.focus_mode = Control.FOCUS_NONE
	_play_button.tooltip_text = "Pause or resume the trace (Space)"
	_play_button.pressed.connect(func() -> void:
		sim.set_running(not sim.running))
	bar.add_child(_play_button)
	_sound_button = Button.new()
	_sound_button.text = "Sound on"
	_sound_button.custom_minimum_size = Vector2(128, 48)
	_sound_button.focus_mode = Control.FOCUS_NONE
	_sound_button.tooltip_text = "Toggle heart-sound audio (P)"
	_sound_button.pressed.connect(_toggle_sound)
	bar.add_child(_sound_button)
	_controls_button = Button.new()
	_controls_button.text = "☰ Controls"
	_controls_button.custom_minimum_size = Vector2(140, 48)
	_controls_button.focus_mode = Control.FOCUS_NONE
	_controls_button.tooltip_text = "Open the control panel (C)"
	_controls_button.add_theme_font_size_override("font_size", 19)
	_controls_button.pressed.connect(func() -> void: controls_requested.emit())
	bar.add_child(_controls_button)


func _divider() -> Control:
	var line := ColorRect.new()
	line.color = ClinicalTheme.BORDER
	line.custom_minimum_size = Vector2(1, 44)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return line


func _vital(parent: HBoxContainer, caption: String, value: String, unit: String,
		font_size: int) -> Label:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.add_child(Widgets.label(caption, 15, ClinicalTheme.TEXT_FAINT))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 3)
	line.alignment = BoxContainer.ALIGNMENT_BEGIN
	var big := Widgets.label(value, font_size, ClinicalTheme.TEXT)
	big.add_theme_font_override("font", ClinicalTheme.FONT_MONO)
	line.add_child(big)
	var small := Widgets.label(unit, 16, ClinicalTheme.TEXT_FAINT)
	small.size_flags_vertical = Control.SIZE_SHRINK_END
	line.add_child(small)
	box.add_child(line)
	parent.add_child(box)
	return big


func _toggle_sound() -> void:
	sim.sound_on = not sim.sound_on
	sim.changed.emit()


func _sync_labels() -> void:
	if sim.example_active():
		_rhythm_label.text = sim.rhythm_name()
		_hr_label.text = "--"
		_qtc_label.text = "--"
		_pr_label.text = "--"
	else:
		_rhythm_label.text = sim.model.preset_name
		_hr_label.text = sim.heart_rate_text()
	_play_button.text = "Pause" if sim.running else "Resume"
	_sound_button.text = "Sound on" if sim.sound_on else "Sound off"


func _process(_delta: float) -> void:
	if sim == null:
		return
	if sim.example_active():
		if _qtc_label.text != "--":
			_qtc_label.text = "--"
			_pr_label.text = "--"
		return
	var qtc := "%d" % int(round(sim.model.qtc_ms()))
	if _qtc_label.text != qtc:
		_qtc_label.text = qtc
	var pr := "%d" % int(round(sim.model.pr_interval_ms))
	if _pr_label.text != pr:
		_pr_label.text = pr
