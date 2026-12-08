class_name SimState
extends RefCounted
## Application state: the patient model, the monitor clock and UI preferences.
## The monitor, control panel and audio all read from one instance; the UI emits
## [signal changed] after every edit so labels and views can refresh.

signal changed

var model: EcgModel = EcgModel.new()
## Id of the preset currently shown in the rhythm picker.
var preset_id: String = "nsr"
## Monitor time, in seconds. Advances only while [member running].
var sim_time: float = 0.0
var running: bool = true
var sound_on: bool = true
## Lead shown in the large rhythm strip (0 = I ... 11 = V6).
var selected_lead: int = 1
## When true the lead grid is hidden and the strip fills the monitor.
var focus_lead: bool = false
## Monotonic clock that keeps running even while paused, for blink animations.
var ui_time: float = 0.0


func _init() -> void:
	RhythmPresets.apply(model, preset_id)


func advance(delta: float) -> void:
	ui_time += delta
	if running:
		sim_time += clampf(delta, 0.0, 0.1)


func set_preset(id: String) -> void:
	preset_id = id
	RhythmPresets.apply(model, id)
	reset_clock()
	changed.emit()


func select_lead(lead: int) -> void:
	selected_lead = clampi(lead, 0, 11)
	changed.emit()


func set_running(on: bool) -> void:
	running = on
	changed.emit()


## Jump the monitor clock forward by one page so the strip starts clean.
func reset_clock() -> void:
	sim_time = 0.0


## Reset every parameter back to the current preset.
func reset_parameters() -> void:
	RhythmPresets.apply(model, preset_id)
	changed.emit()


func heart_rate_text() -> String:
	match model.rhythm:
		EcgModel.Rhythm.VENTRICULAR_FIB, EcgModel.Rhythm.ASYSTOLE:
			return "--"
		_:
			return str(int(round(model.bpm)))


func qtc_text() -> String:
	return "%d ms" % int(round(model.qtc_ms()))


func rhythm_name() -> String:
	return model.preset_name


func description() -> String:
	return model.preset_description
