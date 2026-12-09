class_name ControlPanel
extends PanelContainer
## Right-hand control column: rhythm picker, physiology sliders, artefacts,
## monitor options and the real patient examples. All edits go through
## [SimState], which emits `changed` so the header, monitor and these controls
## stay in agreement.

signal credits_requested

var sim: SimState

var _rhythm_buttons: Dictionary = {}  # id -> Button
var _sliders: Dictionary = {}  # key -> Widgets.SliderRow
var _descriptions: Label
var _rhythm_title: Label
var _st_segmented: Widgets.Segmented
var _speed_segmented: Widgets.Segmented
var _gain_segmented: Widgets.Segmented
var _simulated_button: Button
var _example_buttons: Dictionary = {}
var _syncing := false


func setup(state: SimState) -> void:
	sim = state
	_build()
	sim.changed.connect(_sync)
	_sync()


func _build() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = ClinicalTheme.PANEL_BG
	sb.border_color = ClinicalTheme.BORDER
	sb.border_width_left = 1
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	add_theme_stylebox_override("panel", sb)

	var scroll := Widgets.scroll_area()
	add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_theme_constant_override("separation", 12)
	scroll.add_child(column)

	column.add_child(_rhythm_section())
	column.add_child(_example_section())
	column.add_child(_rate_section())
	column.add_child(_axis_section())
	column.add_child(_interval_section())
	column.add_child(_amplitude_section())
	column.add_child(_st_section())
	column.add_child(_artefact_section())
	column.add_child(_monitor_section())
	column.add_child(Widgets.spacer(8))
	var disclaimer := Widgets.label(
		"Educational simulation only — not for clinical use.",
		15, ClinicalTheme.WARN)
	disclaimer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(disclaimer)
	var credits := Button.new()
	credits.text = "About & credits — sources & licences"
	credits.focus_mode = Control.FOCUS_NONE
	credits.custom_minimum_size = Vector2(0, 52)
	credits.add_theme_font_size_override("font_size", 18)
	credits.tooltip_text = "Data sources, licences and attribution (I)"
	credits.pressed.connect(func() -> void: credits_requested.emit())
	column.add_child(credits)


# ---------------------------------------------------------------------------
# Sections
# ---------------------------------------------------------------------------

func _rhythm_section() -> Control:
	var card := Widgets.card("Rhythm")
	var box := card.body
	_rhythm_title = Widgets.label(sim.model.preset_name, 25, ClinicalTheme.TEXT)
	_rhythm_title.add_theme_font_override("font", ClinicalTheme.FONT_SEMIBOLD)
	box.add_child(_rhythm_title)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for item: Dictionary in RhythmPresets.LIST:
		var button := Button.new()
		button.text = item["name"]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.add_theme_font_size_override("font_size", 17)
		button.custom_minimum_size = Vector2(0, 50)
		button.tooltip_text = "Load preset: %s" % item["name"]
		var id: String = item["id"]
		button.pressed.connect(func() -> void: sim.set_preset(id))
		grid.add_child(button)
		_rhythm_buttons[id] = button
	box.add_child(grid)
	_descriptions = Widgets.label("", 17, ClinicalTheme.TEXT_FAINT)
	_descriptions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_descriptions)
	return card


## Real, openly-licensed clinical recordings bundled with the app (CC BY 4.0,
## see docs/DATA-SOURCES.md). Shown instead of the synthetic rhythm while one
## is selected.
func _example_section() -> Control:
	var card := Widgets.card("Real patient ECGs — PTB-XL")
	var box := card.body
	var blurb := Widgets.label(
		"12-lead recordings (10 s at 100 Hz), licensed CC BY 4.0 for reuse "
		+ "including commercial use, with attribution. Educational comparison "
		+ "only — not for diagnosis.",
		15, ClinicalTheme.TEXT_FAINT)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(blurb)
	_simulated_button = Button.new()
	_simulated_button.text = "Simulated ECG (the simulator)"
	_simulated_button.toggle_mode = true
	_simulated_button.focus_mode = Control.FOCUS_NONE
	_simulated_button.custom_minimum_size = Vector2(0, 50)
	_simulated_button.add_theme_font_size_override("font_size", 17)
	_simulated_button.pressed.connect(func() -> void: sim.set_example(""))
	box.add_child(_simulated_button)
	if not sim.examples.ok:
		var missing := Widgets.label("Example data unavailable in this build.",
			15, ClinicalTheme.WARN)
		missing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(missing)
		return card
	for group: Dictionary in sim.examples.grouped():
		box.add_child(Widgets.heading(str(group["title"])))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		for record: ExampleLibrary.ExampleRecord in group["items"]:
			var button := Button.new()
			var code := str(record.scp_codes.keys()[0]) if not record.scp_codes.is_empty() else "—"
			button.text = "#%s · %s" % [record.record_id, code]
			button.toggle_mode = true
			button.focus_mode = Control.FOCUS_NONE
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.clip_text = true
			button.custom_minimum_size = Vector2(0, 48)
			button.add_theme_font_size_override("font_size", 17)
			var demo := record.demographics()
			var tooltip := ("PTB-XL #%s — SCP %s" % [record.record_id, record.scp_summary()])
			if not demo.is_empty():
				tooltip += " · " + demo
			tooltip += "\nReal patient recording, CC BY 4.0 (Wagner et al.). Educational use only."
			button.tooltip_text = tooltip
			var id := record.id
			button.pressed.connect(func() -> void: sim.set_example(id))
			grid.add_child(button)
			_example_buttons[id] = button
		box.add_child(grid)
	var attribution := Widgets.label(
		"Wagner et al., PTB-XL 1.0.3, CC BY 4.0 · physionet.org/content/ptb-xl/1.0.3",
		13, ClinicalTheme.TEXT_FAINT)
	attribution.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(attribution)
	var source := Button.new()
	source.text = "Open source & licence page"
	source.focus_mode = Control.FOCUS_NONE
	source.custom_minimum_size = Vector2(0, 48)
	source.add_theme_font_size_override("font_size", 16)
	source.tooltip_text = "physionet.org/content/ptb-xl/1.0.3"
	source.pressed.connect(func() -> void:
		OS.shell_open("https://physionet.org/content/ptb-xl/1.0.3/"))
	box.add_child(source)
	return card


func _rate_section() -> Control:
	var card := Widgets.card("Rate")
	var box := card.body
	_add_slider(box, "heart_rate", "Ventricular rate", 20.0, 250.0, 1.0, Widgets.fmt_bpm)
	_add_slider(box, "atrial_rate", "Atrial rate", 40.0, 360.0, 2.0, Widgets.fmt_bpm)
	_add_slider(box, "variability", "Irregularity", 0.0, 0.4, 0.01, Widgets.fmt_percent)
	var rate_note := Widgets.label(
		"Ventricular: 20–40 ventricular escape · 40–60 junctional escape · "
		+ "60–100 normal · 140–250 VT. Atrial is used only by complete heart block "
		+ "(P-wave march) and atrial flutter (sawtooth): sinus/CHB ≈ 60–100, "
		+ "flutter ≈ 250–350.",
		15, ClinicalTheme.TEXT_FAINT)
	rate_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(rate_note)
	return card


func _axis_section() -> Control:
	var card := Widgets.card("Electrical axis")
	var box := card.body
	_add_slider(box, "p_axis", "P wave", -180.0, 180.0, 5.0, Widgets.fmt_deg)
	_add_slider(box, "qrs_axis", "QRS complex", -180.0, 180.0, 5.0, Widgets.fmt_deg)
	_add_slider(box, "t_axis", "T wave", -180.0, 180.0, 5.0, Widgets.fmt_deg)
	return card


func _interval_section() -> Control:
	var card := Widgets.card("Intervals")
	var box := card.body
	_add_slider(box, "pr", "PR interval", 80.0, 320.0, 5.0, Widgets.fmt_ms)
	_add_slider(box, "qrs", "QRS duration", 60.0, 200.0, 5.0, Widgets.fmt_ms)
	_add_slider(box, "qt", "QT interval", 250.0, 550.0, 5.0, Widgets.fmt_ms)
	return card


func _amplitude_section() -> Control:
	var card := Widgets.card("Amplitudes")
	var box := card.body
	_add_slider(box, "p_amp", "P wave", 0.0, 4.0, 0.1, Widgets.fmt_mm)
	_add_slider(box, "qrs_amp", "QRS complex", 0.0, 20.0, 0.5, Widgets.fmt_mm)
	_add_slider(box, "t_amp", "T wave", -4.0, 6.0, 0.25, Widgets.fmt_mm_signed)
	return card


func _st_section() -> Control:
	var card := Widgets.card("ST segment")
	var box := card.body
	_add_slider(box, "st_shift", "ST shift", -4.0, 4.0, 0.25, Widgets.fmt_mm_signed)
	box.add_child(Widgets.label("Distribution", 18, ClinicalTheme.TEXT_FAINT))
	_st_segmented = Widgets.Segmented.new()
	_st_segmented.add_option("Concordant", EcgModel.StPolarity.CONCORDANT)
	_st_segmented.add_option("Discordant", EcgModel.StPolarity.DISCORDANT)
	_st_segmented.add_option("All leads", EcgModel.StPolarity.ALL_ELEVATED)
	_st_segmented.on_select = func(value: Variant) -> void:
		sim.model.st_polarity = value
		sim.changed.emit()
	box.add_child(_st_segmented)
	var explainer := Widgets.label(
		"Concordant: elevation where the T wave is upright. Discordant: ST moves "
		+ "opposite the main QRS deflection.", 15, ClinicalTheme.TEXT_FAINT)
	explainer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(explainer)
	return card


func _artefact_section() -> Control:
	var card := Widgets.card("Artefacts")
	var box := card.body
	_add_slider(box, "tremor", "Muscle tremor", 0.0, 1.0, 0.05, Widgets.fmt_percent)
	_add_slider(box, "wander", "Baseline wander", 0.0, 1.0, 0.05, Widgets.fmt_percent)
	_add_slider(box, "powerline", "50 Hz interference", 0.0, 1.0, 0.05, Widgets.fmt_percent)
	return card


func _monitor_section() -> Control:
	var card := Widgets.card("Monitor")
	var box := card.body
	box.add_child(Widgets.label("Paper speed", 18, ClinicalTheme.TEXT_FAINT))
	_speed_segmented = Widgets.Segmented.new()
	_speed_segmented.add_option("25 mm/s", 25.0)
	_speed_segmented.add_option("50 mm/s", 50.0)
	_speed_segmented.add_option("12.5 mm/s", 12.5)
	_speed_segmented.on_select = func(value: Variant) -> void:
		sim.model.paper_speed_mm_s = value
		sim.changed.emit()
	box.add_child(_speed_segmented)
	box.add_child(Widgets.label("Gain", 18, ClinicalTheme.TEXT_FAINT))
	_gain_segmented = Widgets.Segmented.new()
	_gain_segmented.add_option("5 mm/mV", 5.0)
	_gain_segmented.add_option("10 mm/mV", 10.0)
	_gain_segmented.add_option("20 mm/mV", 20.0)
	_gain_segmented.on_select = func(value: Variant) -> void:
		sim.model.gain_mm_per_mv = value
		sim.changed.emit()
	box.add_child(_gain_segmented)
	var reset := Button.new()
	reset.text = "Reset all parameters"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(func() -> void: sim.reset_parameters())
	box.add_child(Widgets.spacer(2))
	box.add_child(reset)
	return card


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _add_slider(box: VBoxContainer, key: String, title: String, min_value: float,
		max_value: float, step: float, formatter: Callable) -> void:
	var initial: float = _model_values().get(key, 0.0)
	var row := Widgets.slider_row(title, min_value, max_value, step, initial, formatter)
	row.slider.value_changed.connect(func(v: float) -> void: _apply(key, v))
	box.add_child(row)
	_sliders[key] = row


func _model_values() -> Dictionary:
	return {
		"heart_rate": sim.model.bpm,
		"atrial_rate": sim.model.atrial_rate_bpm,
		"variability": sim.model.rhythm_variability,
		"p_axis": sim.model.p_axis_deg,
		"qrs_axis": sim.model.qrs_axis_deg,
		"t_axis": sim.model.t_axis_deg,
		"pr": sim.model.pr_interval_ms,
		"qrs": sim.model.qrs_duration_ms,
		"qt": sim.model.qt_interval_ms,
		"p_amp": sim.model.p_amplitude_mm,
		"qrs_amp": sim.model.qrs_amplitude_mm,
		"t_amp": sim.model.t_amplitude_mm,
		"st_shift": sim.model.st_elevation_mm,
		"tremor": sim.model.muscle_tremor,
		"wander": sim.model.baseline_wander,
		"powerline": sim.model.powerline_noise,
	}


func _apply(key: String, value: float) -> void:
	if _syncing:
		return
	match key:
		"heart_rate":
			sim.model.bpm = value
			sim.model.preset_name = _rate_based_name()
		"atrial_rate":
			sim.model.atrial_rate_bpm = value
		"variability":
			sim.model.rhythm_variability = value
		"p_axis":
			sim.model.p_axis_deg = value
		"qrs_axis":
			sim.model.qrs_axis_deg = value
		"t_axis":
			sim.model.t_axis_deg = value
		"pr":
			sim.model.pr_interval_ms = value
		"qrs":
			sim.model.qrs_duration_ms = value
		"qt":
			sim.model.qt_interval_ms = value
		"p_amp":
			sim.model.p_amplitude_mm = value
		"qrs_amp":
			sim.model.qrs_amplitude_mm = value
		"t_amp":
			sim.model.t_amplitude_mm = value
		"st_shift":
			sim.model.st_elevation_mm = value
		"tremor":
			sim.model.muscle_tremor = value
		"wander":
			sim.model.baseline_wander = value
		"powerline":
			sim.model.powerline_noise = value
	sim.changed.emit()


## Adjusting the rate on a sinus preset re-labels the rhythm honestly.
func _rate_based_name() -> String:
	if sim.model.rhythm != EcgModel.Rhythm.NSR \
			and sim.model.rhythm != EcgModel.Rhythm.SINUS_BRADY \
			and sim.model.rhythm != EcgModel.Rhythm.SINUS_TACHY:
		return sim.model.preset_name
	if sim.model.bpm < 60.0:
		sim.model.rhythm = EcgModel.Rhythm.SINUS_BRADY
		return "Sinus bradycardia"
	if sim.model.bpm > 100.0:
		sim.model.rhythm = EcgModel.Rhythm.SINUS_TACHY
		return "Sinus tachycardia"
	sim.model.rhythm = EcgModel.Rhythm.NSR
	return "Normal sinus rhythm"


## Push the model into every control after a preset change or reset.
func _sync() -> void:
	_syncing = true
	_rhythm_title.text = sim.model.preset_name
	_descriptions.text = sim.model.preset_description
	for id: String in _rhythm_buttons:
		(_rhythm_buttons[id] as Button).set_pressed_no_signal(id == sim.preset_id)
	var values := _model_values()
	for key: String in _sliders:
		var row: Widgets.SliderRow = _sliders[key]
		var value: float = values.get(key, 0.0)
		row.slider.set_value_no_signal(value)
		row.value_label.text = row.formatter.call(value)
	if _simulated_button != null:
		_simulated_button.set_pressed_no_signal(sim.example_id.is_empty())
	for id: String in _example_buttons:
		var example_button: Button = _example_buttons[id]
		example_button.set_pressed_no_signal(id == sim.example_id)
	_st_segmented.set_selected(int(sim.model.st_polarity))
	_speed_segmented.set_selected(_closest_index([25.0, 50.0, 12.5],
			sim.model.paper_speed_mm_s))
	_gain_segmented.set_selected(_closest_index([5.0, 10.0, 20.0],
			sim.model.gain_mm_per_mv))
	_syncing = false


func _closest_index(options: Array, value: float) -> int:
	var best := 0
	var best_distance := INF
	for i in options.size():
		var distance: float = absf(float(options[i]) - value)
		if distance < best_distance:
			best_distance = distance
			best = i
	return best
