class_name SimState
extends RefCounted
## Application state: the patient model, the monitor clock and UI preferences.
## The monitor, control panel and audio all read from one instance; the UI emits
## [signal changed] after every edit so labels and views can refresh.

signal changed

var model: EcgModel = EcgModel.new()
## Id of the preset currently shown in the rhythm picker.
var preset_id: String = "nsr"
## Id of the real patient example on screen ("" = synthetic simulation).
var example_id: String = ""
## Decoded record backing [member example_id], or null in synthetic mode.
var active_example: ExampleLibrary.ExampleRecord = null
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

## Access to the bundled openly-licensed example ECGs (may be !ok if the
## excerpt assets are missing from the export; callers must handle that).
var examples: ExampleLibrary = ExampleLibrary.instance()


func _init() -> void:
	RhythmPresets.apply(model, preset_id)


func advance(delta: float) -> void:
	ui_time += delta
	if running:
		sim_time += clampf(delta, 0.0, 0.1)


func set_preset(id: String) -> void:
	preset_id = id
	active_example = null
	example_id = ""
	RhythmPresets.apply(model, id)
	reset_clock()
	changed.emit()


## Switch the display to a bundled real patient example. Pass "" to return to
## the synthetic simulator. Presets are orthogonal: picking either clears the
## other.
func set_example(id: String) -> void:
	if id.is_empty():
		active_example = null
		example_id = ""
	else:
		var record := examples.by_id(id) if examples.ok else null
		if record == null:
			push_warning("Unknown example id: %s" % id)
			return
		active_example = record
		example_id = id
		preset_id = ""
	reset_clock()
	changed.emit()


func example_active() -> bool:
	return active_example != null


func select_lead(lead: int) -> void:
	selected_lead = clampi(lead, 0, 11)
	changed.emit()


func set_running(on: bool) -> void:
	running = on
	changed.emit()


## Jump the monitor clock forward by one page so the strip starts clean.
func reset_clock() -> void:
	sim_time = 0.0


## Reset every parameter back to the current preset. Also leaves example mode,
## since the real-recording examples have no synthetic parameters to reset.
func reset_parameters() -> void:
	active_example = null
	example_id = ""
	preset_id = preset_id if not preset_id.is_empty() else "nsr"
	RhythmPresets.apply(model, preset_id)
	changed.emit()


func heart_rate_text() -> String:
	if example_active():
		# Real recording; we deliberately do not guess a rate from a
		# non-stationary trace.
		return "--"
	match model.rhythm:
		EcgModel.Rhythm.VENTRICULAR_FIB, EcgModel.Rhythm.ASYSTOLE:
			return "--"
		_:
			return str(int(round(model.bpm)))


func qtc_text() -> String:
	if example_active():
		return "-- ms"
	return "%d ms" % int(round(model.qtc_ms()))


func rhythm_name() -> String:
	if example_active():
		return "PTB-XL · %s · #%s" % [active_example.group, active_example.record_id]
	return model.preset_name


func description() -> String:
	if example_active():
		return "Real patient recording (PTB-XL, CC BY 4.0). %s" % active_example.scp_summary()
	return model.preset_description
