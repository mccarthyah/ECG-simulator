class_name EcgMonitor
extends Control
## The main view: a 12-lead overview grid plus a scrolling rhythm strip drawn
## directly on calibrated ECG paper.
##
## Rendering is immediate mode: every frame re-samples the model analytically
## through [EcgSynth], so scrolling, pausing, scrubbing and changing paper speed
## all work without any stored waveform state.

const PX_PER_MM := 4.0
const GRID_ROWS := 3
const GRID_COLS := 4
const GRID_GAP := 8.0
const STRIP_HEIGHT_FRACTION := 0.34
const MINOR_COLOR := Color(0.56, 0.74, 0.95, 0.07)
const MAJOR_COLOR := Color(0.56, 0.74, 0.95, 0.17)

var sim: SimState

var _grid := Rect2()
var _grid_lines := PackedVector2Array()
var _grid_lines_size := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	var grid_h := (size.y - 24.0) * (1.0 - STRIP_HEIGHT_FRACTION) - GRID_GAP - 12.0
	_grid = Rect2(12.0, 12.0, size.x - 24.0, maxf(grid_h, 100.0))
	_build_grid_lines()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if sim == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), ClinicalTheme.MONITOR_BG, true)
	_ensure_grid()
	draw_multiline(_grid_lines, MINOR_COLOR, 1.0)
	if sim.focus_lead:
		_draw_strip(Rect2(12.0, 12.0, size.x - 24.0, size.y - 24.0))
	else:
		_draw_overview()
		_draw_strip(strip_rect())


func strip_rect() -> Rect2:
	var y := _grid.position.y + _grid.size.y + GRID_GAP
	return Rect2(12.0, y, size.x - 24.0, maxf(size.y - y - 12.0, 80.0))


# ---------------------------------------------------------------------------
# Grid
# ---------------------------------------------------------------------------

func _build_grid_lines() -> void:
	var lines := PackedVector2Array()
	var step := PX_PER_MM
	var x := 0.0
	var i := 0
	while x <= size.x:
		lines.append(Vector2(x, 0))
		lines.append(Vector2(x, size.y))
		x += step
		i += 1
	var y := 0.0
	while y <= size.y:
		lines.append(Vector2(0, y))
		lines.append(Vector2(size.x, y))
		y += step
	_grid_lines = lines
	_grid_lines_size = size


## Redraw the static grid only when the control changes size.
func _ensure_grid() -> void:
	if not _grid_lines_size.is_equal_approx(size):
		_build_grid_lines()


# ---------------------------------------------------------------------------
# Layout / hit testing
# ---------------------------------------------------------------------------

func lead_cell_rect(index: int) -> Rect2:
	var cell_w := (_grid.size.x - GRID_GAP * (GRID_COLS - 1)) / GRID_COLS
	var cell_h := (_grid.size.y - GRID_GAP * (GRID_ROWS - 1)) / GRID_ROWS
	var row := index / GRID_COLS
	var col := index % GRID_COLS
	return Rect2(_grid.position + Vector2(col * (cell_w + GRID_GAP), row * (cell_h + GRID_GAP)),
			Vector2(cell_w, cell_h))


## Which overview lead is under `position`, or -1.
func overview_hit(position: Vector2) -> int:
	if sim == null or sim.focus_lead:
		return -1
	for i in 12:
		if lead_cell_rect(i).has_point(position):
			return i
	return -1


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw_overview() -> void:
	draw_rect(_grid, Color(0.015, 0.024, 0.037, 0.55), true)
	for i in 12:
		var cell := lead_cell_rect(i)
		var selected := i == sim.selected_lead
		draw_rect(cell, Color(0, 0, 0, 0.30), true)
		if selected:
			draw_rect(cell.grow(1.0), Color(0.24, 0.86, 0.59, 0.9), false, 1.5)
		_draw_lead_wave(cell, i, 1.3, 0.55)
		var label_color := ClinicalTheme.ACCENT if selected else ClinicalTheme.TEXT_DIM
		draw_string(ClinicalTheme.FONT_SEMIBOLD, cell.position + Vector2(7, 23),
				EcgModel.LEAD_NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 19, label_color)
	draw_rect(_grid.grow(1.0), ClinicalTheme.BORDER, false, 1.0)


func _draw_strip(area: Rect2) -> void:
	draw_rect(area, Color(0.012, 0.02, 0.031, 0.92), true)
	draw_rect(area.grow(1.0), ClinicalTheme.BORDER2, false, 1.0)
	_draw_lead_wave(area, sim.selected_lead, 2.0, 1.0)
	var label := EcgModel.LEAD_NAMES[sim.selected_lead]
	draw_string(ClinicalTheme.FONT_SEMIBOLD, area.position + Vector2(10, 28), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 24, ClinicalTheme.ACCENT)
	if sim.active_example != null:
		var credit := "REAL PATIENT — PTB-XL #%s · CC BY 4.0" % sim.active_example.record_id
		var credit_size := ClinicalTheme.FONT_MONO.get_string_size(credit,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		draw_string(ClinicalTheme.FONT_MONO,
				Vector2(area.position.x + area.size.x - credit_size.x - 10, area.position.y + 26),
				credit, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, ClinicalTheme.CYAN)
	elif sim.model.rhythm == EcgModel.Rhythm.VENTRICULAR_FIB \
			or sim.model.rhythm == EcgModel.Rhythm.ASYSTOLE:
		var warning := "CHECK PULSE"
		var w := ClinicalTheme.FONT_BOLD.get_string_size(warning,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(ClinicalTheme.FONT_BOLD,
				area.position + Vector2(area.size.x - w - 10, 24), warning,
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, ClinicalTheme.DANGER)
	var info := "%.0f mm/s   %.0f mm/mV" % [sim.model.paper_speed_mm_s,
			sim.model.gain_mm_per_mv]
	var info_size := ClinicalTheme.FONT_MONO.get_string_size(info,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
	draw_string(ClinicalTheme.FONT_MONO,
			area.position + Vector2(area.size.x - info_size.x - 10, area.size.y - 10),
			info, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, ClinicalTheme.TEXT_FAINT)
	_draw_calibration(area)


## Linear-interpolated sample of a bundled real recording at time `t`
## (wraps through the 10 s excerpt seamlessly).
func _sample_example(record: ExampleLibrary.ExampleRecord, lead: int, t: float) -> float:
	var n := record.samples_per_lead
	var t_local := fposmod(t, record.duration_s())
	var pos: float = t_local * float(record.sampling_rate)
	var base_index := floorf(pos)
	var i0 := int(base_index) % n
	var i1 := (i0 + 1) % n
	var frac: float = pos - base_index
	var samples: PackedFloat32Array = record.leads[lead]
	return lerpf(samples[i0], samples[i1], frac)


## Sample `lead` across `area`, with "now" at the right edge.
func _draw_lead_wave(area: Rect2, lead: int, width: float, alpha: float) -> void:
	var model := sim.model
	var paper_speed := maxf(model.paper_speed_mm_s, 1.0)
	var gain := maxf(model.gain_mm_per_mv, 0.1)
	var duration := area.size.x / PX_PER_MM / paper_speed
	var t_now := sim.sim_time
	var t_start := t_now - duration
	var peaks := PackedFloat32Array()
	if sim.active_example == null:
		peaks = EcgSynth.build_timeline(model, t_now, 0.0, duration + 0.6)
	var baseline := area.position.y + area.size.y * 0.60
	var points := PackedVector2Array()
	var x := 0.0
	while x <= area.size.x:
		var t := t_start + x / PX_PER_MM / paper_speed
		var mv: float
		if sim.active_example != null:
			mv = _sample_example(sim.active_example, lead, t)
		else:
			mv = EcgSynth.sample_voltage(model, lead, t, peaks)
		points.append(Vector2(area.position.x + x, baseline - mv * gain * PX_PER_MM))
		x += 1.0
	if points.size() < 2:
		return
	var color := Color(0.24, 0.88, 0.6, alpha)
	draw_polyline(points, color, width, true)
	if not sim.running and alpha >= 1.0:
		draw_rect(area, Color(0, 0, 0, 0.12), true)


## 1 mV calibration pulse in the bottom-right of the strip.
func _draw_calibration(area: Rect2) -> void:
	var w := 22.0
	var h := 1.0 * sim.model.gain_mm_per_mv * PX_PER_MM
	h = clampf(h, 12.0, area.size.y * 0.7)
	var x0 := area.position.x + area.size.x - w - 12.0
	var y0 := area.position.y + area.size.y - 14.0
	var pts := PackedVector2Array([
		Vector2(x0, y0), Vector2(x0, y0 - h), Vector2(x0 + w * 0.35, y0 - h),
		Vector2(x0 + w * 0.35, y0), Vector2(x0 + w * 0.65, y0),
		Vector2(x0 + w * 0.65, y0 - h), Vector2(x0 + w, y0 - h),
		Vector2(x0 + w, y0),
	])
	draw_polyline(pts, Color(0.55, 0.75, 1.0, 0.45), 1.3, true)
	draw_string(ClinicalTheme.FONT_MONO, Vector2(x0, y0 - h - 6), "1 mV",
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, ClinicalTheme.TEXT_FAINT)
