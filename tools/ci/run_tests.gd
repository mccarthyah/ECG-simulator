extends SceneTree
## Headless self-tests for the ECG synthesiser, run in CI before the export.
## Usage: godot --headless --path . --script res://tools/ci/run_tests.gd

var failures := 0
var checks := 0


func _init() -> void:
	_run()
	print("")
	if failures > 0:
		print("FAIL: %d of %d checks failed" % [failures, checks])
		quit(1)
	else:
		print("PASS: %d checks" % checks)
		quit(0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("  FAIL  ", message)


func approx(a: float, b: float, tolerance: float) -> bool:
	return absf(a - b) <= tolerance


func _run() -> void:
	print("ECG synth self-tests")
	_test_model_defaults()
	_test_presets()
	_test_timeline()
	_test_waveform_shape()
	_test_axes()
	_test_noise_determinism()
	_test_lead_relationships()
	_test_all_rhythms_render()
	print("  done")


func _test_model_defaults() -> void:
	var model := EcgModel.new()
	check(model.has_ventricular_beats(), "NSR produces ventricular beats")
	check(model.has_p_waves(), "NSR produces P waves")
	# Bazett: QTc = QT / sqrt(RR in seconds). 400 ms at 72 bpm -> 438 ms.
	check(approx(model.qtc_ms(), 400.0 / sqrt(60.0 / 72.0), 2.0),
		"QTc of 400 ms at 72 bpm is ~438 ms (Bazett)")
	RhythmPresets.apply(model, "nsr")
	check(model.preset_name == "Normal sinus rhythm", "default preset name")


func _test_presets() -> void:
	var expected := {
		"nsr": EcgModel.Rhythm.NSR,
		"brady": EcgModel.Rhythm.SINUS_BRADY,
		"tachy": EcgModel.Rhythm.SINUS_TACHY,
		"arrhy": EcgModel.Rhythm.SINUS_ARRHYTHMIA,
		"flutter": EcgModel.Rhythm.ATRIAL_FLUTTER,
		"afib": EcgModel.Rhythm.ATRIAL_FIB,
		"svt": EcgModel.Rhythm.SVT,
		"chb": EcgModel.Rhythm.COMPLETE_HEART_BLOCK,
		"paced": EcgModel.Rhythm.PACEMAKER,
		"vt": EcgModel.Rhythm.VENTRICULAR_TACHY,
		"vfib": EcgModel.Rhythm.VENTRICULAR_FIB,
		"asystole": EcgModel.Rhythm.ASYSTOLE,
	}
	var model := EcgModel.new()
	for id: String in expected:
		RhythmPresets.apply(model, id)
		check(model.rhythm == expected[id], "preset %s sets rhythm" % id)
		check(model.preset_name != "", "preset %s has a name" % id)
		check(model.preset_description != "", "preset %s has a description" % id)
	RhythmPresets.apply(model, "unknown_preset_xyz")
	check(model.rhythm == EcgModel.Rhythm.NSR, "unknown preset falls back to NSR")


func _test_timeline() -> void:
	var model := EcgModel.new()
	model.bpm = 72.0
	var peaks := EcgSynth.build_timeline(model, 10.0, 0.0, 5.0)
	check(peaks.size() >= 6 and peaks.size() <= 8, "1.2 s R-R over 5 s gives ~5 beats")
	var rr := peaks[1] - peaks[0]
	check(approx(rr, 60.0 / 72.0, 0.001), "R-R matches 72 bpm")
	check(EcgSynth.last_beat(peaks, 10.0) <= 10.0, "last beat is not in the future")
	check(EcgSynth.next_beat(peaks, 9.0) > 9.0, "next beat is in the future")
	# Irregular rhythms must produce varying intervals.
	model.rhythm = EcgModel.Rhythm.ATRIAL_FIB
	model.irregular_rhythm = true
	var fib := EcgSynth.build_timeline(model, 20.0, 0.0, 10.0)
	check(fib.size() > 5, "AF produces a beat timeline")
	var min_rr := 100.0
	var max_rr := 0.0
	for i in range(1, fib.size()):
		var delta := fib[i] - fib[i - 1]
		min_rr = minf(min_rr, delta)
		max_rr = maxf(max_rr, delta)
	check(max_rr - min_rr > 0.05, "AF R-R intervals vary")


func _test_waveform_shape() -> void:
	var model := EcgModel.new()
	var peaks := EcgSynth.build_timeline(model, 5.0, 0.0, 2.0)
	var last := EcgSynth.last_beat(peaks, 5.0)
	var peak_mv := EcgSynth.sample_voltage(model, EcgSynth.Lead.II, last, peaks)
	check(peak_mv > 0.5, "lead II R wave exceeds 0.5 mV")
	# T wave should be upright in lead II for a normal axis.
	var t_mv := EcgSynth.sample_voltage(model, EcgSynth.Lead.II, last + 0.28, peaks)
	check(t_mv > 0.02, "lead II T wave is positive")
	# P wave roughly 160 ms before the R peak.
	var p_mv := EcgSynth.sample_voltage(model, EcgSynth.Lead.II, last - 0.16, peaks)
	check(p_mv > 0.01, "lead II P wave is positive")
	# The signal is continuous: no jump much larger than the R wave.
	var previous := EcgSynth.sample_voltage(model, 1, last - 0.2, peaks)
	var max_step := 0.0
	var t := last - 0.2
	while t < last + 0.6:
		var v := EcgSynth.sample_voltage(model, 1, t, peaks)
		max_step = maxf(max_step, absf(v - previous))
		previous = v
		t += 0.002
	print("    max step %.3f" % max_step)
	check(max_step < 0.6, "waveform has no discontinuities")
	# aVR should be negative in normal sinus rhythm.
	var avr := EcgSynth.sample_voltage(model, EcgSynth.Lead.AVR, last, peaks)
	check(avr < 0.0, "aVR QRS is negative in normal sinus rhythm")


func _test_axes() -> void:
	var model := EcgModel.new()
	model.qrs_axis_deg = -60.0
	var w := EcgSynth.lead_weights(model, EcgSynth.Lead.I)
	check(w.y > 0.4, "left axis: lead I is positive")
	w = EcgSynth.lead_weights(model, EcgSynth.Lead.AVF)
	check(w.y < -0.4, "left axis: aVF is negative")
	model.qrs_axis_deg = 120.0
	w = EcgSynth.lead_weights(model, EcgSynth.Lead.III)
	check(w.y > 0.9, "right axis: lead III is strongly positive")
	w = EcgSynth.lead_weights(model, EcgSynth.Lead.I)
	check(w.y < 0.0, "right axis: lead I flips negative")


func _test_noise_determinism() -> void:
	var a := EcgModel.new()
	var b := EcgModel.new()
	a.muscle_tremor = 0.8
	b.muscle_tremor = 0.8
	var peaks := EcgSynth.build_timeline(a, 3.0, 0.0, 2.0)
	var va := EcgSynth.sample_voltage(a, 2, 3.1234, peaks)
	var vb := EcgSynth.sample_voltage(b, 2, 3.1234, peaks)
	check(approx(va, vb, 0.000001), "noise is deterministic for the same model")
	check(absf(EcgSynth.sample_voltage(a, 2, 3.5, peaks)
		- EcgSynth.sample_voltage(a, 2, 3.5, peaks)) < 0.000001,
		"sampling is repeatable")


func _test_lead_relationships() -> void:
	var model := EcgModel.new()
	RhythmPresets.apply(model, "nsr")
	# Einthoven: II = I + III at any instant.
	var peaks := EcgSynth.build_timeline(model, 8.0, 0.0, 2.0)
	var last := EcgSynth.last_beat(peaks, 8.0)
	var t := last
	var err := 0.0
	while t < last + 0.4:
		var lead_1 := EcgSynth.sample_voltage(model, 0, t, peaks)
		var lead_2 := EcgSynth.sample_voltage(model, 1, t, peaks)
		var lead_3 := EcgSynth.sample_voltage(model, 2, t, peaks)
		err = maxf(err, absf(lead_2 - (lead_1 + lead_3)))
		t += 0.004
	check(err < 0.05, "Einthoven: II = I + III (max err %.3f mV)" % err)
	# V1 rS and V5/V6 dominant R: R-wave progression.
	var v1 := EcgSynth.sample_voltage(model, 6, last, peaks)
	var v6 := EcgSynth.sample_voltage(model, 11, last, peaks)
	check(absf(v1) < 0.35, "V1 has a small R wave")
	check(v6 > 0.25, "V6 has a tall R wave")


func _test_all_rhythms_render() -> void:
	var model := EcgModel.new()
	for item: Dictionary in RhythmPresets.LIST:
		RhythmPresets.apply(model, item["id"])
		var peaks := EcgSynth.build_timeline(model, 12.0, 0.0, 4.0)
		var total := 0.0
		var samples := 0
		var t := 8.0
		while t < 12.0:
			for lead in 12:
				var v := EcgSynth.sample_voltage(model, lead, t, peaks)
				check(not is_nan(v) and not is_inf(v),
					"%s lead %d is finite" % [item["id"], lead])
				total += absf(v)
				samples += 1
			t += 0.05
		var mean := total / maxf(float(samples), 1.0)
		if item["id"] == "asystole":
			check(mean < 0.05, "asystole is nearly flat (mean %.3f)" % mean)
		else:
			check(mean > 0.005, "%s produces signal (mean %.3f)" % [item["id"], mean])
