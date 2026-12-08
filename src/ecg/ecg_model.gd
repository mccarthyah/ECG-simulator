class_name EcgModel
extends RefCounted
## Parameters that fully describe a simulated 12-lead ECG.
##
## This is plain data: the UI mutates fields, [EcgSynth] reads them, and
## [RhythmPresets] writes them. Nothing here touches the scene tree, so the same
## code runs in the browser and in headless tests.

## Cardiac rhythms the simulator can produce. Not every rhythm uses every
## control; [RhythmPresets] documents the ones that matter for each preset.
enum Rhythm {
	NSR,
	SINUS_BRADY,
	SINUS_TACHY,
	SINUS_ARRHYTHMIA,
	ATRIAL_FLUTTER,
	ATRIAL_FIB,
	SVT,
	COMPLETE_HEART_BLOCK,
	PACEMAKER,
	VENTRICULAR_TACHY,
	VENTRICULAR_FIB,
	ASYSTOLE,
}

## Beats that take over the ventricles in complete AV block.
enum EscapeRhythm {
	JUNCTIONAL,  ## narrow QRS, 40-60 bpm
	VENTRICULAR, ## broad QRS, 20-40 bpm
}

## Which leads show ST elevation when a global elevation is applied.
enum StPolarity {
	CONCORDANT, ## elevation where the T wave is upright, depression elsewhere
	DISCORDANT, ## ST moves opposite to the main QRS deflection
	ALL_ELEVATED, ## elevation in every lead (pericarditis-like)
}

const LEAD_NAMES: PackedStringArray = [
	"I", "II", "III", "aVR", "aVL", "aVF", "V1", "V2", "V3", "V4", "V5", "V6",
]

## Every lead's name plus pseudo-leads for the monitor.
const MONITOR_LEADS: PackedStringArray = [
	"I", "II", "III", "aVR", "aVL", "aVF", "V1", "V2", "V3", "V4", "V5", "V6",
]

## Rhythm / conduction
var rhythm: Rhythm = Rhythm.NSR
## Ventricular rate. For flutter and complete AV block the atrial rate is
## carried separately in [member atrial_rate_bpm].
## Clinical envelopes (adult, teaching reference): 20-40 ventricular escape,
## 40-60 junctional escape, 60-100 normal sinus, 100+ tachycardia,
## 100-250 VT (above 250 is ventricular flutter). Slider: 20-250 bpm.
var bpm: float = 72.0
var irregular_rhythm: bool = false
var rhythm_variability: float = 0.12
## Atrial rate, read only by the rhythms with an independent atrial process:
## complete heart block (P-wave march; sinus/CHB ~ 60-100, can range 40-150)
## and atrial flutter (sawtooth; 250-350 typical, ~300 classic). Slider: 40-360.
var atrial_rate_bpm: float = 300.0
var flutter_conduction: int = 4
var escape_rhythm: EscapeRhythm = EscapeRhythm.JUNCTIONAL
var pacer_atrial_capture: bool = true

## Timing, in milliseconds.
var pr_interval_ms: float = 160.0
var qrs_duration_ms: float = 90.0
var qt_interval_ms: float = 400.0

## Mean electrical axes, in degrees (0 = left/lead I, 90 = inferior/aVF).
var p_axis_deg: float = 60.0
var qrs_axis_deg: float = 60.0
var t_axis_deg: float = 45.0

## Amplitudes, in millimetres on ECG paper (10 mm = 1 mV at standard gain).
var p_amplitude_mm: float = 1.5
var qrs_amplitude_mm: float = 12.0
var t_amplitude_mm: float = 3.0

## Repolarisation.
var st_elevation_mm: float = 0.0
var st_polarity: StPolarity = StPolarity.CONCORDANT
## Per-lead ST offsets in millimetres (regional infarction patterns).
var st_offsets_mm: PackedFloat32Array = PackedFloat32Array()

## Noise / artefacts, 0..1.
var muscle_tremor: float = 0.0
var baseline_wander: float = 0.0
var powerline_noise: float = 0.0

## Display preferences carried with the patient.
var paper_speed_mm_s: float = 25.0
var gain_mm_per_mv: float = 10.0

## Human-readable label of the current preset, set by [RhythmPresets].
var preset_name: String = "Normal sinus rhythm"
var preset_description: String = "Sinus rhythm, 72 bpm, normal axis and intervals."


func _init() -> void:
	st_offsets_mm.resize(12)
	st_offsets_mm.fill(0.0)


func duplicate_model() -> EcgModel:
	var copy := EcgModel.new()
	copy.rhythm = rhythm
	copy.bpm = bpm
	copy.irregular_rhythm = irregular_rhythm
	copy.rhythm_variability = rhythm_variability
	copy.atrial_rate_bpm = atrial_rate_bpm
	copy.flutter_conduction = flutter_conduction
	copy.escape_rhythm = escape_rhythm
	copy.pacer_atrial_capture = pacer_atrial_capture
	copy.pr_interval_ms = pr_interval_ms
	copy.qrs_duration_ms = qrs_duration_ms
	copy.qt_interval_ms = qt_interval_ms
	copy.p_axis_deg = p_axis_deg
	copy.qrs_axis_deg = qrs_axis_deg
	copy.t_axis_deg = t_axis_deg
	copy.p_amplitude_mm = p_amplitude_mm
	copy.qrs_amplitude_mm = qrs_amplitude_mm
	copy.t_amplitude_mm = t_amplitude_mm
	copy.st_elevation_mm = st_elevation_mm
	copy.st_polarity = st_polarity
	copy.st_offsets_mm = st_offsets_mm.duplicate()
	copy.muscle_tremor = muscle_tremor
	copy.baseline_wander = baseline_wander
	copy.powerline_noise = powerline_noise
	copy.paper_speed_mm_s = paper_speed_mm_s
	copy.gain_mm_per_mv = gain_mm_per_mv
	copy.preset_name = preset_name
	copy.preset_description = preset_description
	return copy


## Whether the rhythm produces ventricular beats at all.
func has_ventricular_beats() -> bool:
	return rhythm != Rhythm.VENTRICULAR_FIB and rhythm != Rhythm.ASYSTOLE


## Whether the rhythm has a P wave preceding each QRS.
func has_p_waves() -> bool:
	match rhythm:
		Rhythm.NSR, Rhythm.SINUS_BRADY, Rhythm.SINUS_TACHY, Rhythm.SINUS_ARRHYTHMIA:
			return pr_interval_ms > 20.0
		Rhythm.SVT:
			return true
		Rhythm.PACEMAKER:
			return pacer_atrial_capture
		_:
			return false


## QT interval corrected for heart rate, using Bazett's formula.
func qtc_ms() -> float:
	var rr_s := 60.0 / maxf(bpm, 1.0)
	return qt_interval_ms / sqrt(rr_s)


## Effective ventricular rate, including flutter conduction and escape rhythms.
func effective_bpm() -> float:
	if rhythm == Rhythm.VENTRICULAR_FIB or rhythm == Rhythm.ASYSTOLE:
		return 0.0
	return bpm


func rhythm_label() -> String:
	return preset_name
