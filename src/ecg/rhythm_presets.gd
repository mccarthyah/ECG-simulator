class_name RhythmPresets
extends RefCounted
## Bundled rhythms and pathologies. Each preset rewrites the [EcgModel] in
## place, so individual controls can still be nudged afterwards.

## A group of presets shown together in the rhythm picker.
class Group:
	var title: String
	var items: Array[Dictionary] = []

	func _init(group_title: String) -> void:
		title = group_title


const GROUP_ORDER: PackedStringArray = [
	"Sinus rhythm",
	"Atrial arrhythmia",
	"Conduction",
	"Ventricular",
	"Arrest",
]

const LIST: Array[Dictionary] = [
	{"id": "nsr", "name": "Normal sinus rhythm", "group": "Sinus rhythm"},
	{"id": "brady", "name": "Sinus bradycardia", "group": "Sinus rhythm"},
	{"id": "tachy", "name": "Sinus tachycardia", "group": "Sinus rhythm"},
	{"id": "arrhy", "name": "Sinus arrhythmia", "group": "Sinus rhythm"},
	{"id": "flutter", "name": "Atrial flutter", "group": "Atrial arrhythmia"},
	{"id": "afib", "name": "Atrial fibrillation", "group": "Atrial arrhythmia"},
	{"id": "svt", "name": "Supraventricular tachycardia", "group": "Atrial arrhythmia"},
	{"id": "chb", "name": "Complete heart block", "group": "Conduction"},
	{"id": "paced", "name": "Pacemaker rhythm", "group": "Conduction"},
	{"id": "vt", "name": "Ventricular tachycardia", "group": "Ventricular"},
	{"id": "vfib", "name": "Ventricular fibrillation", "group": "Ventricular"},
	{"id": "asystole", "name": "Asystole", "group": "Arrest"},
]


## Apply the preset named `id` to `model`. Unknown ids fall back to NSR.
static func apply(model: EcgModel, id: String) -> void:
	# Start from a sane, normal baseline so presets are independent.
	_apply_baseline(model)
	match id:
		"nsr":
			_set_preset(model, "Normal sinus rhythm",
				"Rate 72 bpm. Normal axis, intervals and amplitudes.")
		"brady":
			model.rhythm = EcgModel.Rhythm.SINUS_BRADY
			model.bpm = 46.0
			_set_preset(model, "Sinus bradycardia",
				"Sinus rhythm below 60 bpm. Long R-R intervals, QT may lengthen.")
		"tachy":
			model.rhythm = EcgModel.Rhythm.SINUS_TACHY
			model.bpm = 128.0
			model.pr_interval_ms = 140.0
			model.qt_interval_ms = 300.0
			model.p_amplitude_mm = 1.8
			_set_preset(model, "Sinus tachycardia",
				"Sinus rhythm above 100 bpm. Shortened R-R and QT intervals.")
		"arrhy":
			model.rhythm = EcgModel.Rhythm.SINUS_ARRHYTHMIA
			model.bpm = 68.0
			model.irregular_rhythm = true
			model.rhythm_variability = 0.18
			_set_preset(model, "Sinus arrhythmia",
				"Normal sinus beats with respiratory variation in R-R interval.")
		"flutter":
			model.rhythm = EcgModel.Rhythm.ATRIAL_FLUTTER
			model.bpm = 75.0
			model.atrial_rate_bpm = 300.0
			model.flutter_conduction = 4
			model.p_amplitude_mm = 2.2
			model.qrs_amplitude_mm = 11.0
			model.p_axis_deg = 90.0
			_set_preset(model, "Atrial flutter",
				"Sawtooth flutter waves at 300 bpm with 4:1 conduction (ventricular rate 75).")
		"afib":
			model.rhythm = EcgModel.Rhythm.ATRIAL_FIB
			model.bpm = 96.0
			model.irregular_rhythm = true
			model.rhythm_variability = 0.22
			model.p_amplitude_mm = 0.0
			model.qrs_amplitude_mm = 10.0
			model.baseline_wander = 0.25
			_set_preset(model, "Atrial fibrillation",
				"No P waves, fine fibrillatory baseline and an irregularly irregular R-R interval.")
		"svt":
			model.rhythm = EcgModel.Rhythm.SVT
			model.bpm = 176.0
			model.p_amplitude_mm = 0.0
			model.pr_interval_ms = 90.0
			model.qrs_duration_ms = 80.0
			model.qt_interval_ms = 270.0
			model.qrs_amplitude_mm = 9.0
			_set_preset(model, "Supraventricular tachycardia",
				"Narrow-complex tachycardia at 176 bpm; P waves are hidden in the T waves.")
		"chb":
			model.rhythm = EcgModel.Rhythm.COMPLETE_HEART_BLOCK
			model.bpm = 42.0
			model.atrial_rate_bpm = 78.0
			model.escape_rhythm = EcgModel.EscapeRhythm.JUNCTIONAL
			model.qrs_duration_ms = 96.0
			model.qt_interval_ms = 480.0
			model.p_amplitude_mm = 1.6
			_set_preset(model, "Complete heart block",
				"P waves march independently at 78 bpm; a junctional escape rhythm "
				+ "drives the ventricles at 42 bpm.")
		"paced":
			model.rhythm = EcgModel.Rhythm.PACEMAKER
			model.bpm = 70.0
			model.pacer_atrial_capture = true
			model.pr_interval_ms = 160.0
			model.qrs_duration_ms = 150.0
			model.qt_interval_ms = 460.0
			model.qrs_amplitude_mm = 11.0
			model.qrs_axis_deg = -30.0
			model.t_axis_deg = 90.0
			_set_preset(model, "Pacemaker rhythm",
				"A-V sequential pacing: atrial and ventricular pacing spikes precede each beat.")
		"vt":
			model.rhythm = EcgModel.Rhythm.VENTRICULAR_TACHY
			model.bpm = 188.0
			model.qrs_duration_ms = 150.0
			model.qt_interval_ms = 340.0
			model.qrs_amplitude_mm = 14.0
			model.qrs_axis_deg = -55.0
			model.t_axis_deg = 120.0
			model.p_amplitude_mm = 0.0
			_set_preset(model, "Ventricular tachycardia",
				"Wide-complex tachycardia at 188 bpm with a left axis and dissociated P waves.")
		"vfib":
			model.rhythm = EcgModel.Rhythm.VENTRICULAR_FIB
			model.bpm = 300.0
			model.qrs_amplitude_mm = 6.0
			model.p_amplitude_mm = 0.0
			model.muscle_tremor = 0.15
			_set_preset(model, "Ventricular fibrillation",
				"Chaotic coarse fibrillation: no identifiable QRS complexes, no palpable pulse.")
		"asystole":
			model.rhythm = EcgModel.Rhythm.ASYSTOLE
			model.bpm = 0.0
			model.p_amplitude_mm = 0.0
			model.qrs_amplitude_mm = 0.0
			model.t_amplitude_mm = 0.0
			model.baseline_wander = 0.3
			_set_preset(model, "Asystole", "No electrical activity: flat line with baseline drift only.")
		_:
			_set_preset(model, "Normal sinus rhythm",
				"Rate 72 bpm. Normal axis, intervals and amplitudes.")


static func _set_preset(model: EcgModel, name: String, description: String) -> void:
	model.preset_name = name
	model.preset_description = description


static func _apply_baseline(model: EcgModel) -> void:
	model.rhythm = EcgModel.Rhythm.NSR
	model.bpm = 72.0
	model.irregular_rhythm = false
	model.rhythm_variability = 0.12
	model.atrial_rate_bpm = 300.0
	model.flutter_conduction = 4
	model.escape_rhythm = EcgModel.EscapeRhythm.JUNCTIONAL
	model.pacer_atrial_capture = true
	model.pr_interval_ms = 160.0
	model.qrs_duration_ms = 90.0
	model.qt_interval_ms = 400.0
	model.p_axis_deg = 60.0
	model.qrs_axis_deg = 60.0
	model.t_axis_deg = 45.0
	model.p_amplitude_mm = 1.5
	model.qrs_amplitude_mm = 12.0
	model.t_amplitude_mm = 3.0
	model.st_elevation_mm = 0.0
	model.st_polarity = EcgModel.StPolarity.CONCORDANT
	if model.st_offsets_mm.size() != 12:
		model.st_offsets_mm.resize(12)
	model.st_offsets_mm.fill(0.0)
	model.muscle_tremor = 0.0
	model.baseline_wander = 0.0
	model.powerline_noise = 0.0
