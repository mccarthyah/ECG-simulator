class_name AboutOverlay
extends Control
## "About & credits" sheet, opened with I (or the button at the bottom of the
## Controls sheet). Shows everything the open licences require to travel with
## the app: the disclaimer, the bundled data sources with their attribution
## strings, licence links and what was changed.

const REPO_URL := "https://github.com/mccarthyah/ECG-simulator"
const PTBXL_URL := "https://physionet.org/content/ptb-xl/1.0.3/"
const CC_BY_URL := "https://creativecommons.org/licenses/by/4.0/"

var _panel: PanelContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	visible = false


func toggle() -> void:
	visible = not visible


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = ClinicalTheme.PANEL_BG
	sb.border_color = ClinicalTheme.BORDER2
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 24.0
	sb.content_margin_right = 24.0
	sb.content_margin_top = 20.0
	sb.content_margin_bottom = 20.0
	_panel.add_theme_stylebox_override("panel", sb)
	var vp := get_viewport_rect().size
	var width := minf(640.0, vp.x - 32.0)
	var body_height := clampf(vp.y * 0.62, 260.0, 560.0)
	_panel.custom_minimum_size = Vector2(width, 0)
	center.add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_panel.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	var title := Widgets.label("About & credits", 26, ClinicalTheme.TEXT)
	title.add_theme_font_override("font", ClinicalTheme.FONT_SEMIBOLD)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var close := Button.new()
	close.text = "✕ Close"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(124, 54)
	close.add_theme_font_size_override("font_size", 19)
	close.pressed.connect(func() -> void: visible = false)
	header.add_child(close)
	column.add_child(header)

	var scroll := Widgets.scroll_area()
	scroll.custom_minimum_size = Vector2(0, body_height)
	scroll.size_flags_vertical = Control.SIZE_FILL
	column.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.mouse_filter = Control.MOUSE_FILTER_PASS
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)

	content.add_child(_heading("ECG Simulator"))
	content.add_child(_body(
		"An interactive 12-lead ECG for learning. The synthetic rhythms are "
		+ "computed live from a parameter model (axes, intervals, amplitudes, "
		+ "ST shifts, artefacts). Educational use only — not a medical device, "
		+ "not for diagnosis, triage or treatment."))
	content.add_child(_body("Source: " + REPO_URL))

	content.add_child(_heading("Real patient ECGs — PTB-XL"))
	content.add_child(_body(
		"The 20 real patient examples bundled with this app are excerpts from "
		+ "PTB-XL, a large publicly available electrocardiography dataset."))
	content.add_child(_body(
		"Wagner P, Strodthoff N, Bousseljot R, Samek W, Schaeffter T. "
		+ "PTB-XL, a large publicly available electrocardiography dataset. "
		+ "Scientific Data 7, 154 (2020). DOI: 10.13026/kfzx-aw45"))
	content.add_child(_body(
		"Licensed under Creative Commons Attribution 4.0 International "
		+ "(CC BY 4.0): " + CC_BY_URL + ". Commercial use is permitted "
		+ "with attribution."))
	content.add_child(_body(
		"Required attribution: Wagner et al., PTB-XL, CC BY 4.0, "
		+ PTBXL_URL))
	content.add_child(_body(
		"Changes made: 10-second excerpts of the 100 Hz version "
		+ "(records100), stored per record as 12 leads × 1000 samples, "
		+ "converted from millivolts to int16 microvolts, with each lead's "
		+ "mean (DC) removed. No other modification. Excerpt selection: the "
		+ "four abnormal SCP-ECG diagnostic superclasses (MI, STTC, CD, HYP) "
		+ "plus NORM controls, highest statement likelihood first. Every "
		+ "record's provenance (source, record id, SCP/SNOMED codes, age, raw "
		+ "sex code, licence, DOI, attribution) is in index.json inside the "
		+ "app's data folder."))
	content.add_child(_small(
		"Only PTB-XL is bundled. Other openly licensed corpora reviewed for "
		+ "this project (PTB-XL+, PTB Diagnostic, Chapman–Shaoxing, CinC "
		+ "Challenge 2020, MIT-BIH — all CC BY 4.0 or ODC-By 1.0) are listed "
		+ "in docs/DATA-SOURCES.md but are not included in this build. "
		+ "MIMIC-IV-ECG is deliberately not used: it requires a credentialed "
		+ "data use agreement and cannot be redistributed in a web app."))

	content.add_child(_heading("Your rights"))
	content.add_child(_body(
		"The bundled excerpts are CC BY 4.0 (see above): reuse, adapt and "
		+ "redistribute — including commercially — as long as you keep the "
		+ "attribution. Other corpora reviewed for this project are listed in "
		+ "docs/DATA-SOURCES.md with their terms."))

	var open := Button.new()
	open.text = "Open the PTB-XL source page"
	open.focus_mode = Control.FOCUS_NONE
	open.custom_minimum_size = Vector2(0, 50)
	open.add_theme_font_size_override("font_size", 18)
	open.tooltip_text = PTBXL_URL
	open.pressed.connect(func() -> void: OS.shell_open(PTBXL_URL))
	column.add_child(open)


func _heading(text: String) -> Label:
	return Widgets.heading(text)


func _body(text: String) -> Label:
	var label := Widgets.label(text, 18, ClinicalTheme.TEXT_DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _small(text: String) -> Label:
	var label := Widgets.label(text, 15, ClinicalTheme.TEXT_FAINT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
