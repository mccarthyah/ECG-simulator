class_name EcgSynth
extends RefCounted
## Deterministic 12-lead ECG waveform synthesiser.
##
## One pure function, [method sample_voltage], answers "what voltage (mV) would
## this lead record, `t` seconds after the most recent R peak?" Every rhythm is
## built from a handful of analytic waves, so no waveform tables are stored,
## every control is instantaneous, and the engine can be exercised headlessly.
##
## Conventions:
##   * `t` is in seconds relative to the most recent R peak (`t = 0`); the
##     previous beat's T wave and neighbouring P waves therefore appear at
##     negative `t`, exactly like a real strip.
##   * Voltages are in mV; standard paper is 10 mm/mV and 25 mm/s.
##   * Angles are frontal-plane: 0 deg = lead I, 60 deg = lead II, 90 deg = aVF,
##     -30 deg = aVL, 120 deg = lead III.

enum Lead {
	I = 0,
	II = 1,
	III = 2,
	AVR = 3,
	AVL = 4,
	AVF = 5,
	V1 = 6,
	V2 = 7,
	V3 = 8,
	V4 = 9,
	V5 = 10,
	V6 = 11,
}

## Frontal-plane axes of the six limb leads, in degrees.
const LIMB_AXES: Array[float] = [0.0, 60.0, 120.0, -150.0, -30.0, 90.0]

## Goldberger's augmented limb leads record 1/sqrt(3) of their axis projection.
const GOLDBERGER_SCALE := 0.577350269

## Lead II shape of a textbook normal sinus beat: P ~0.12 mV, R ~1.25 mV,
## T ~0.29 mV before the model's amplitude multipliers are applied.
const P_SCALE_MV := 0.12
const QRS_SCALE_MV := 0.80
const T_SCALE_MV := 0.32

## Chest lead R-wave progression (fractions of the model's QRS amplitude).
const CHEST_GAINS_QRS: Array[float] = [0.08, 0.22, 0.48, 0.95, 1.00, 0.78]
const CHEST_GAINS_P: Array[float] = [0.45, 0.70, 1.00, 0.85, 0.70, 0.50]
const CHEST_GAINS_T: Array[float] = [0.45, 0.90, 1.10, 1.15, 1.00, 0.80]

## Chest leads look at the heart from their own angles, V1 front to V6 side.
const CHEST_AXES_QRS: Array[float] = [112.0, 96.0, 80.0, 60.0, 45.0, 30.0]
const CHEST_AXES_P: Array[float] = [52.0, 56.0, 60.0, 62.0, 64.0, 66.0]
const CHEST_AXES_T: Array[float] = [35.0, 45.0, 55.0, 60.0, 62.0, 62.0]

## Gaussian widths of the waves, seconds.
const P_WIDTH := 0.024
const Q_WIDTH := 0.011
const R_WIDTH := 0.012
const S_WIDTH := 0.012
## The T wave is asymmetric: slow rise, faster fall.
const T_RISE := 0.062
const T_FALL := 0.038

## Wide-complex beats (VT, paced) use these wider, spaced lobes.
const WIDE_Q_WIDTH := 0.021
const WIDE_R_WIDTH := 0.025
const WIDE_S_WIDTH := 0.020


# ---------------------------------------------------------------------------
# Timeline helpers
# ---------------------------------------------------------------------------

## Half-width (s) of one beat: how long its waveform can extend after its R peak.
static func beat_half_width(model: EcgModel) -> float:
	var qrs := model.qrs_duration_ms * 0.001
	var qt := model.qt_interval_ms * 0.001
	return clampf(maxf(qt, qrs * 2.0) + 0.12, 0.20, 1.00)


## Seconds to look behind "now" for P waves of the beat still being drawn.
static func beat_lookbehind(model: EcgModel) -> float:
	var pr := model.pr_interval_ms * 0.001
	return clampf(pr + 0.45, 0.30, 0.90)


## Instantaneous R-R interval in seconds for `beat_index`, including the
## deterministic irregularity of sinus arrhythmia and atrial fibrillation.
static func rr_seconds(model: EcgModel, beat_index: int) -> float:
	var base := 60.0 / maxf(model.bpm, 1.0)
	match model.rhythm:
		EcgModel.Rhythm.SINUS_ARRHYTHMIA:
			var breathe := sin(float(beat_index) * 0.68)
			var jitter := 0.015 * sin(float(beat_index) * 2.63)
			return base * (1.0 + model.rhythm_variability * 0.4 * breathe + jitter)
		EcgModel.Rhythm.ATRIAL_FIB:
			var wobble := 0.55 * sin(float(beat_index) * 1.71) \
					+ 0.35 * sin(float(beat_index) * 4.13 + 1.0)
			return base * clampf(1.0 + model.rhythm_variability * wobble, 0.55, 1.55)
		EcgModel.Rhythm.VENTRICULAR_FIB:
			return base * (1.0 + 0.18 * sin(float(beat_index) * 2.11))
		_:
			return base


## Build the R-peak times covering [now - behind, now + ahead], in seconds.
## Anchored to `anchor` so the trace is stable while the monitor scrolls.
static func build_timeline(
	model: EcgModel,
	now: float,
	ahead: float,
	behind: float,
	anchor: float = 0.0
) -> PackedFloat32Array:
	var peaks := PackedFloat32Array()
	if not model.has_ventricular_beats():
		return peaks
	var irregular := model.rhythm == EcgModel.Rhythm.SINUS_ARRHYTHMIA \
			or model.rhythm == EcgModel.Rhythm.ATRIAL_FIB \
			or model.rhythm == EcgModel.Rhythm.VENTRICULAR_FIB
	var rr_base := rr_seconds(model, 0)
	if not irregular:
		var first := int(floor((now - behind - anchor) / rr_base))
		var last := int(ceil((now + ahead - anchor) / rr_base))
		for i in range(first, last + 1):
			peaks.append(anchor + float(i) * rr_base)
		return peaks
	# Irregular rhythms: walk beat-to-beat. The starting beat index is derived
	# from elapsed time, so the same phase is produced for the same monitor time.
	var beat := int(floor((now - behind - anchor) / rr_base)) - 2
	var t := anchor + float(beat) * rr_base
	var guard := 0
	while t < now + ahead and guard < 4000:
		peaks.append(t)
		t += rr_seconds(model, beat)
		beat += 1
		guard += 1
	return peaks


## The R peak of the beat containing time `now` (-INF if none).
static func last_beat(peaks: PackedFloat32Array, now: float) -> float:
	var best := -INF
	for p in peaks:
		if p <= now + 0.0001:
			best = maxf(best, p)
	return best


## The first R peak after `now` (INF if none).
static func next_beat(peaks: PackedFloat32Array, now: float) -> float:
	var best := INF
	for p in peaks:
		if p > now:
			best = minf(best, p)
	return best


# ---------------------------------------------------------------------------
# Lead projection
# ---------------------------------------------------------------------------

static func _proj(axis_deg: float, lead_axis_deg: float) -> float:
	return cos(deg_to_rad(axis_deg - lead_axis_deg))


## Weight (roughly -1..1) of the P, QRS and T contributions seen by `lead`.
## `w.w` is the sign of the dominant QRS deflection.
static func lead_weights(model: EcgModel, lead: int) -> Vector4:
	var p_w: float
	var q_w: float
	var t_w: float
	if lead <= 5:
		p_w = _proj(model.p_axis_deg, LIMB_AXES[lead])
		q_w = _proj(model.qrs_axis_deg, LIMB_AXES[lead])
		t_w = _proj(model.t_axis_deg, LIMB_AXES[lead])
		if lead >= 3:
			p_w *= GOLDBERGER_SCALE
			q_w *= GOLDBERGER_SCALE
			t_w *= GOLDBERGER_SCALE
	else:
		var c := lead - 6
		p_w = _proj(model.p_axis_deg, CHEST_AXES_P[c]) * CHEST_GAINS_P[c]
		q_w = _proj(model.qrs_axis_deg, CHEST_AXES_QRS[c]) * CHEST_GAINS_QRS[c]
		t_w = _proj(model.t_axis_deg, CHEST_AXES_T[c]) * CHEST_GAINS_T[c]
	return Vector4(p_w, q_w, t_w, signf(q_w) if absf(q_w) > 0.02 else 1.0)


# ---------------------------------------------------------------------------
# Wave primitives
# ---------------------------------------------------------------------------

static func _gauss(x: float, sigma: float) -> float:
	var z := x / sigma
	return exp(-0.5 * z * z)


## Asymmetric T wave: a slow rise over T_RISE and a faster fall over T_FALL.
static func _t_wave(x: float, stretch: float) -> float:
	var s := (T_RISE if x < 0.0 else T_FALL) * stretch
	return _gauss(x, s)


## Normal narrow QRS (qRs) as three Gaussians, centred on the R peak.
static func _narrow_qrs(x: float, qrs_s: float) -> float:
	var stretch := clampf(qrs_s / 0.085, 0.8, 2.4)
	var q := -0.12 * _gauss(x + 0.45 * qrs_s, Q_WIDTH * stretch)
	var r := _gauss(x, R_WIDTH * stretch)
	var s := -0.18 * _gauss(x - 0.55 * qrs_s, S_WIDTH * stretch)
	return q + r + s


## Wide bizarre complex (VT, paced beats): broad, dominant, with early and late
## notches so it never looks like a stretched narrow QRS.
static func _wide_qrs(x: float, qrs_s: float) -> float:
	var stretch := clampf(qrs_s / 0.15, 0.8, 1.8)
	var main := _gauss(x, WIDE_R_WIDTH * stretch)
	var early := -0.35 * _gauss(x + 0.55 * qrs_s, WIDE_Q_WIDTH * stretch)
	var late := -0.55 * _gauss(x - 0.62 * qrs_s, WIDE_S_WIDTH * stretch)
	return main + early + late


# ---------------------------------------------------------------------------
# Component generators
# ---------------------------------------------------------------------------

## Atrial activity at monitor time `now`, in mV for the projected lead.
static func _p_activity(
	model: EcgModel,
	now: float,
	w: Vector4,
	peaks: PackedFloat32Array
) -> float:
	if model.p_amplitude_mm <= 0.001:
		return 0.0
	var p_mv := P_SCALE_MV * (model.p_amplitude_mm / 1.5) * w.x
	if model.rhythm == EcgModel.Rhythm.PACEMAKER:
		return 0.0
	match model.rhythm:
		EcgModel.Rhythm.ATRIAL_FLUTTER:
			return _flutter_wave(model, p_mv, now)
		EcgModel.Rhythm.ATRIAL_FIB:
			return _fibrillation_wave(p_mv * 0.55, now)
		EcgModel.Rhythm.COMPLETE_HEART_BLOCK:
			# P waves march at their own rate, independent of the ventricles.
			var p_rr := 60.0 / maxf(model.atrial_rate_bpm, 30.0)
			var phase := fmod(now + 0.37, p_rr)
			var d := phase - p_rr * 0.5
			return _gauss(d, P_WIDTH) * p_mv
		EcgModel.Rhythm.SVT:
			# Retrograde P waves hide in the ST segment; keep them small.
			var pr_s := model.pr_interval_ms * 0.001
			var last := last_beat(peaks, now)
			if last > -INF:
				return _gauss(now - (last - pr_s), P_WIDTH) * p_mv * 0.35
			return 0.0
		_:
			var pr := model.pr_interval_ms * 0.001
			if pr < 0.02:
				return 0.0
			var p := 0.0
			for p_t in peaks:
				p += _gauss(now - (p_t - pr), P_WIDTH)
			return p * p_mv


## Sawtooth flutter waves (classic in the inferior leads).
static func _flutter_wave(model: EcgModel, amp_mv: float, now: float) -> float:
	var period := 60.0 / maxf(model.atrial_rate_bpm, 60.0)
	var phase := fmod(now / period + 0.15, 1.0)
	var saw := -phase if phase < 0.5 else phase - 1.0
	return saw * amp_mv


## Fine chaotic baseline for atrial fibrillation (filtered deterministic noise).
static func _fibrillation_wave(amp_mv: float, now: float) -> float:
	var f := 5.4 + 2.0 * sin(now * 0.31)
	var v := sin(TAU * f * now) * 0.5 + sin(TAU * (f * 1.9 + 3.1) * now) * 0.3 \
			+ sin(TAU * (f * 3.3 - 6.7) * now) * 0.2
	return v * amp_mv


## One QRS complex, in mV, at `x` seconds from its R peak.
static func _qrs_voltage(model: EcgModel, x: float, w: Vector4) -> float:
	var qrs_s := model.qrs_duration_ms * 0.001
	var amp := QRS_SCALE_MV * (maxf(model.qrs_amplitude_mm, 0.1) / 12.0)
	var shape: float
	var polarity: float
	var wide_rhythm := model.rhythm == EcgModel.Rhythm.VENTRICULAR_TACHY \
			or model.rhythm == EcgModel.Rhythm.PACEMAKER \
			or (model.rhythm == EcgModel.Rhythm.COMPLETE_HEART_BLOCK \
			and model.escape_rhythm == EcgModel.EscapeRhythm.VENTRICULAR)
	if wide_rhythm:
		shape = _wide_qrs(x, maxf(qrs_s, 0.14))
		if model.rhythm == EcgModel.Rhythm.COMPLETE_HEART_BLOCK:
			shape *= 0.75
		# Wide beats have a blunt axis response: most leads pick up a big,
		# mostly signed deflection rather than a cosine falloff.
		polarity = signf(w.y) * (0.35 + 0.65 * absf(w.y))
	else:
		shape = _narrow_qrs(x, qrs_s)
		polarity = w.y
		if absf(polarity) < 0.20:
			# Leads nearly perpendicular to the mean axis show a small rS.
			polarity *= 0.35
	return shape * polarity * amp


## The T wave belonging to the beat that peaked at `peak_t`, in mV.
static func _t_voltage(model: EcgModel, now: float, peak_t: float, w: Vector4) -> float:
	var qt := model.qt_interval_ms * 0.001
	var qrs := model.qrs_duration_ms * 0.001
	var amp := T_SCALE_MV * (model.t_amplitude_mm / 3.0)
	var stretch := clampf(qt / 0.40, 0.6, 1.7)
	if model.rhythm == EcgModel.Rhythm.VENTRICULAR_TACHY \
			or model.rhythm == EcgModel.Rhythm.PACEMAKER:
		# Broad, discordant T waves follow wide complexes.
		var disc := -signf(w.y) if absf(w.y) > 0.02 else 1.0
		return _gauss(now - (peak_t + 0.33), 0.075 * stretch) * disc * amp * 1.4
	var t_sign := signf(w.z) if absf(w.z) > 0.02 else 1.0
	var offset := maxf(qt - 0.34 * qrs, 0.17)
	return _t_wave(now - peak_t - offset, stretch) * t_sign * absf(w.z) * amp


## ST-segment offset (mV): a smooth plateau from the J point into the T wave.
static func _st_voltage(
	model: EcgModel,
	lead: int,
	now: float,
	peak_t: float,
	w: Vector4
) -> float:
	var lead_offset := 0.0
	if not model.st_offsets_mm.is_empty():
		lead_offset = float(model.st_offsets_mm[clampi(lead, 0, model.st_offsets_mm.size() - 1)])
	var global_offset := 0.0
	if absf(model.st_elevation_mm) > 0.001:
		match model.st_polarity:
			EcgModel.StPolarity.CONCORDANT:
				global_offset = model.st_elevation_mm * w.z
			EcgModel.StPolarity.DISCORDANT:
				global_offset = -model.st_elevation_mm * signf(w.y) * absf(w.z)
			EcgModel.StPolarity.ALL_ELEVATED:
				global_offset = model.st_elevation_mm
	var total_mm := lead_offset + global_offset
	if absf(total_mm) < 0.001:
		return 0.0
	var j_point := peak_t + model.qrs_duration_ms * 0.001 * 0.5
	var t_end := peak_t + model.qt_interval_ms * 0.001 - 0.075
	var x := now - j_point
	if x < 0.0:
		return 0.0
	var ramp := clampf(x / 0.03, 0.0, 1.0)
	var fade := clampf((t_end - now) / 0.05, 0.0, 1.0)
	return total_mm * 0.1 * ramp * fade


## Pacing spike (about 3 ms wide) at `at_t`, in mV, largest in the inferior
## leads where a right-ventricular pacing lead is usually seen.
static func _spike_voltage(now: float, at_t: float, lead: int) -> float:
	var x := now - at_t
	if absf(x) > 0.008:
		return 0.0
	var amp_scale := 1.0 if lead == 1 or lead == 2 or lead == 5 else 0.55
	return 2.2 * amp_scale * _gauss(x, 0.0015)


# ---------------------------------------------------------------------------
# Noise (deterministic pseudo-random, stable while scrubbing)
# ---------------------------------------------------------------------------

static func _noise(model: EcgModel, lead: int, now: float) -> float:
	var v := 0.0
	if model.muscle_tremor > 0.001:
		var seed := float(lead) * 7.31
		var n := 0.0
		for k in range(4):
			var f := 17.0 + float(k) * 11.0 + 5.0 * sin(float(k) * 2.3 + seed)
			n += sin(TAU * f * now + seed * float(k + 1)) * (0.6 - 0.1 * float(k))
		v += n * 0.02 * model.muscle_tremor
	if model.powerline_noise > 0.001:
		v += sin(TAU * 50.0 * now + float(lead)) * 0.012 * model.powerline_noise
	if model.baseline_wander > 0.001:
		v += sin(TAU * 0.28 * now + float(lead) * 0.4) * 0.08 * model.baseline_wander
	return v


# ---------------------------------------------------------------------------
# Main entry points
# ---------------------------------------------------------------------------

## Coarse ventricular fibrillation: smooth, wandering, irregular waves.
static func _vfib_voltage(model: EcgModel, lead: int, now: float) -> float:
	var amp := 0.18 * (1.0 + 0.5 * sin(now * 0.9 + float(lead) * 0.7))
	var f1 := 3.1 + 0.5 * sin(now * 0.43)
	var f2 := 5.7 + 0.7 * sin(now * 0.61 + 1.3)
	var f3 := 8.3 + 1.1 * sin(now * 0.29 + 2.1)
	var v := sin(TAU * f1 * now + float(lead)) * amp
	v += sin(TAU * f2 * now + float(lead) * 1.7) * amp * 0.6
	v += sin(TAU * f3 * now + float(lead) * 2.3) * amp * 0.35
	return v + _noise(model, lead, now)


## Sample `lead` at monitor time `now` (seconds). `peaks` is the ventricular
## R-peak timeline produced by [method build_timeline].
static func sample_voltage(
	model: EcgModel,
	lead: int,
	now: float,
	peaks: PackedFloat32Array
) -> float:
	lead = clampi(lead, 0, 11)
	if model.rhythm == EcgModel.Rhythm.ASYSTOLE:
		return _noise(model, lead, now) * 0.4
	if model.rhythm == EcgModel.Rhythm.VENTRICULAR_FIB:
		return _vfib_voltage(model, lead, now)
	var w := lead_weights(model, lead)
	var half_width := beat_half_width(model)
	var v := 0.0
	# Beats superpose (everything is a sum of localised waves), so sample every
	# peak in the window — not just the most recent one. Using only `last`
	# teleports the QRS origin the moment `now` crosses a peak, which shows up
	# as a step in the trace (and breaks the continuity the tests require).
	for peak in peaks:
		var x := now - peak
		# Every wave is localised; skip beats too far past or too far ahead.
		if x > half_width or x < -(half_width + 0.5):
			continue
		v += _qrs_voltage(model, x, w)
		v += _t_voltage(model, now, peak, w)
		v += _st_voltage(model, lead, now, peak, w)
		if model.rhythm == EcgModel.Rhythm.PACEMAKER:
			v += _spike_voltage(now, peak, lead)
			if model.pacer_atrial_capture:
				v += _spike_voltage(now, peak - model.pr_interval_ms * 0.001, lead) * 0.45
	v += _p_activity(model, now, w, peaks)
	v += _noise(model, lead, now)
	return v


## Sample lead II at monitor time `now`, for audio and beat detection.
static func sample_lead_ii(model: EcgModel, now: float, peaks: PackedFloat32Array) -> float:
	return sample_voltage(model, Lead.II, now, peaks)
