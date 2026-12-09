//! Deterministic 12-lead ECG waveform synthesiser.
//! 1:1 port of src/ecg/ecg_synth.gd.
//!
//! Conventions:
//!   * Voltages are in millivolts; standard paper is 10 mm/mV, 25 mm/s.
//!   * Angles are frontal-plane degrees (0 = I, 60 = II, 90 = aVF, −30 = aVL).
//!   * All waves are analytic Gaussians, so the signal is continuous and the
//!     whole engine is deterministic (no random state anywhere).

use crate::model::{EcgModel, EscapeRhythm, Rhythm, StPolarity};
use std::f64::consts::TAU;

/// Frontal-plane axes of the six limb leads, in degrees.
pub const LIMB_AXES: [f64; 6] = [0.0, 60.0, 120.0, -150.0, -30.0, 90.0];

/// Goldberger's augmented limb leads record 1/sqrt(3) of their axis projection.
pub const GOLDBERGER_SCALE: f64 = 0.577_350_269;

/// Lead II shape of a textbook normal sinus beat, before model multipliers.
pub const P_SCALE_MV: f64 = 0.12;
pub const QRS_SCALE_MV: f64 = 0.80;
pub const T_SCALE_MV: f64 = 0.32;

/// Chest lead gains (fractions of the model's QRS/P/T amplitude).
pub const CHEST_GAINS_QRS: [f64; 6] = [0.08, 0.22, 0.48, 0.95, 1.00, 0.78];
pub const CHEST_GAINS_P: [f64; 6] = [0.45, 0.70, 1.00, 0.85, 0.70, 0.50];
pub const CHEST_GAINS_T: [f64; 6] = [0.45, 0.90, 1.10, 1.15, 1.00, 0.80];

/// Chest leads: V1 front → V6 side, own angles for QRS/P/T.
pub const CHEST_AXES_QRS: [f64; 6] = [112.0, 96.0, 80.0, 60.0, 45.0, 30.0];
pub const CHEST_AXES_P: [f64; 6] = [52.0, 56.0, 60.0, 62.0, 64.0, 66.0];
pub const CHEST_AXES_T: [f64; 6] = [35.0, 45.0, 55.0, 60.0, 62.0, 62.0];

/// Gaussian widths of the waves, seconds.
pub const P_WIDTH: f64 = 0.024;
pub const Q_WIDTH: f64 = 0.011;
pub const R_WIDTH: f64 = 0.012;
pub const S_WIDTH: f64 = 0.012;
/// Asymmetric T wave: slow rise, faster fall.
pub const T_RISE: f64 = 0.062;
pub const T_FALL: f64 = 0.038;
/// Wide-complex lobes (VT, paced).
pub const WIDE_Q_WIDTH: f64 = 0.021;
pub const WIDE_R_WIDTH: f64 = 0.025;
pub const WIDE_S_WIDTH: f64 = 0.020;

/// Monitor-lead indices.
pub struct Lead;
impl Lead {
    pub const I: usize = 0;
    pub const II: usize = 1;
    pub const III: usize = 2;
    pub const AVR: usize = 3;
    pub const AVL: usize = 4;
    pub const AVF: usize = 5;
    pub const V1: usize = 6;
    pub const V2: usize = 7;
    pub const V3: usize = 8;
    pub const V4: usize = 9;
    pub const V5: usize = 10;
    pub const V6: usize = 11;
}

fn signf(v: f64) -> f64 {
    if v > 0.0 {
        1.0
    } else if v < 0.0 {
        -1.0
    } else {
        0.0
    }
}

/// Weights of the P/QRS/T contributions for one lead, plus the sign of the
/// dominant QRS deflection (`w.s`).
#[derive(Clone, Copy, Debug)]
pub struct LeadWeights {
    pub p: f64,
    pub qrs: f64,
    pub t: f64,
    pub s: f64,
}

fn proj(axis_deg: f64, lead_axis_deg: f64) -> f64 {
    (axis_deg - lead_axis_deg).to_radians().cos()
}

/// Weight (roughly −1..1) of the P, QRS and T contributions seen by `lead`.
pub fn lead_weights(model: &EcgModel, lead: usize) -> LeadWeights {
    let (p_w, q_w, t_w) = if lead <= 5 {
        let mut p = proj(model.p_axis_deg, LIMB_AXES[lead]);
        let mut q = proj(model.qrs_axis_deg, LIMB_AXES[lead]);
        let mut t = proj(model.t_axis_deg, LIMB_AXES[lead]);
        if lead >= 3 {
            p *= GOLDBERGER_SCALE;
            q *= GOLDBERGER_SCALE;
            t *= GOLDBERGER_SCALE;
        }
        (p, q, t)
    } else {
        let c = lead - 6;
        (
            proj(model.p_axis_deg, CHEST_AXES_P[c]) * CHEST_GAINS_P[c],
            proj(model.qrs_axis_deg, CHEST_AXES_QRS[c]) * CHEST_GAINS_QRS[c],
            proj(model.t_axis_deg, CHEST_AXES_T[c]) * CHEST_GAINS_T[c],
        )
    };
    let s = if q_w.abs() > 0.02 { signf(q_w) } else { 1.0 };
    LeadWeights { p: p_w, qrs: q_w, t: t_w, s }
}

/// Half-width (s) of one beat: how long its waveform can extend after its R peak.
pub fn beat_half_width(model: &EcgModel) -> f64 {
    let qrs = model.qrs_duration_ms * 0.001;
    let qt = model.qt_interval_ms * 0.001;
    (qt.max(qrs * 2.0) + 0.12).clamp(0.20, 1.00)
}

/// Seconds to look behind `now` for P waves of the beat still being drawn.
pub fn beat_lookbehind(model: &EcgModel) -> f64 {
    let pr = model.pr_interval_ms * 0.001;
    (pr + 0.45).clamp(0.30, 0.90)
}

/// Instantaneous R-R interval (s) for `beat_index`, including the
/// deterministic irregularity of sinus arrhythmia and atrial fibrillation.
pub fn rr_seconds(model: &EcgModel, beat_index: i64) -> f64 {
    let base = 60.0 / model.bpm.max(1.0);
    match model.rhythm {
        Rhythm::SinusArrhythmia => {
            let breathe = (beat_index as f64 * 0.68).sin();
            let jitter = 0.015 * (beat_index as f64 * 2.63).sin();
            base * (1.0 + model.rhythm_variability * 0.4 * breathe + jitter)
        }
        Rhythm::AtrialFib => {
            let wobble = 0.55 * (beat_index as f64 * 1.71).sin()
                + 0.35 * (beat_index as f64 * 4.13 + 1.0).sin();
            base * (1.0 + model.rhythm_variability * wobble).clamp(0.55, 1.55)
        }
        Rhythm::VentricularFib => base * (1.0 + 0.18 * (beat_index as f64 * 2.11).sin()),
        _ => base,
    }
}

/// Build the R-peak times covering `[now − behind, now + ahead]`, in seconds.
/// Anchored to `anchor` so the trace is stable while the monitor scrolls.
pub fn build_timeline(
    model: &EcgModel,
    now: f64,
    ahead: f64,
    behind: f64,
    anchor: f64,
) -> Vec<f64> {
    let mut peaks: Vec<f64> = Vec::new();
    if !model.has_ventricular_beats() {
        return peaks;
    }
    let irregular = matches!(
        model.rhythm,
        Rhythm::SinusArrhythmia | Rhythm::AtrialFib | Rhythm::VentricularFib
    );
    let rr_base = rr_seconds(model, 0);
    if !irregular {
        let first = ((now - behind - anchor) / rr_base).floor() as i64;
        let last = ((now + ahead - anchor) / rr_base).ceil() as i64;
        for i in first..=last {
            peaks.push(anchor + i as f64 * rr_base);
        }
        return peaks;
    }
    // Irregular rhythms: walk beat-to-beat. Starting beat index derives from
    // elapsed time so the same phase is produced for the same monitor time.
    let mut beat = (((now - behind - anchor) / rr_base).floor() as i64) - 2;
    let mut t = anchor + beat as f64 * rr_base;
    let mut guard = 0;
    while t < now + ahead && guard < 4000 {
        peaks.push(t);
        t += rr_seconds(model, beat);
        beat += 1;
        guard += 1;
    }
    peaks
}

/// The R peak of the beat containing time `now` (−inf if none).
pub fn last_beat(peaks: &[f64], now: f64) -> f64 {
    let mut best = f64::NEG_INFINITY;
    for &p in peaks {
        if p <= now + 0.0001 {
            best = best.max(p);
        }
    }
    best
}

/// The first R peak after `now` (inf if none).
pub fn next_beat(peaks: &[f64], now: f64) -> f64 {
    let mut best = f64::INFINITY;
    for &p in peaks {
        if p > now {
            best = best.min(p);
        }
    }
    best
}

// ---------------------------------------------------------------------------
// Wave primitives
// ---------------------------------------------------------------------------

fn gauss(x: f64, sigma: f64) -> f64 {
    let z = x / sigma;
    (-0.5 * z * z).exp()
}

/// Asymmetric T wave: slow rise over T_RISE, faster fall over T_FALL.
fn t_wave(x: f64, stretch: f64) -> f64 {
    let s = if x < 0.0 { T_RISE * stretch } else { T_FALL * stretch };
    gauss(x, s)
}

/// Normal narrow QRS (qRs) as three Gaussians, centred on the R peak.
fn narrow_qrs(x: f64, qrs_s: f64) -> f64 {
    let stretch = (qrs_s / 0.085).clamp(0.8, 2.4);
    let q = -0.12 * gauss(x + 0.45 * qrs_s, Q_WIDTH * stretch);
    let r = gauss(x, R_WIDTH * stretch);
    let s = -0.18 * gauss(x - 0.55 * qrs_s, S_WIDTH * stretch);
    q + r + s
}

/// Wide bizarre complex (VT, paced beats): broad, dominant, early/late notches.
fn wide_qrs(x: f64, qrs_s: f64) -> f64 {
    let stretch = (qrs_s / 0.15).clamp(0.8, 1.8);
    let main = gauss(x, WIDE_R_WIDTH * stretch);
    let early = -0.35 * gauss(x + 0.55 * qrs_s, WIDE_Q_WIDTH * stretch);
    let late = -0.55 * gauss(x - 0.62 * qrs_s, WIDE_S_WIDTH * stretch);
    main + early + late
}

// ---------------------------------------------------------------------------
// Component generators
// ---------------------------------------------------------------------------

/// Atrial activity at monitor time `now`, in mV for the projected lead.
fn p_activity(model: &EcgModel, now: f64, w: LeadWeights, peaks: &[f64]) -> f64 {
    if model.p_amplitude_mm <= 0.001 {
        return 0.0;
    }
    let p_mv = P_SCALE_MV * (model.p_amplitude_mm / 1.5) * w.p;
    if model.rhythm == Rhythm::Pacemaker {
        return 0.0;
    }
    match model.rhythm {
        Rhythm::AtrialFlutter => flutter_wave(model, p_mv, now),
        Rhythm::AtrialFib => fibrillation_wave(p_mv * 0.55, now),
        Rhythm::CompleteHeartBlock => {
            // P waves march at their own rate, independent of the ventricles.
            let p_rr = 60.0 / model.atrial_rate_bpm.max(30.0);
            let phase = (now + 0.37) % p_rr;
            let d = phase - p_rr * 0.5;
            gauss(d, P_WIDTH) * p_mv
        }
        Rhythm::Svt => {
            // Retrograde P waves hide in the ST segment; keep them small.
            let pr_s = model.pr_interval_ms * 0.001;
            let last = last_beat(peaks, now);
            if last.is_finite() {
                gauss(now - (last - pr_s), P_WIDTH) * p_mv * 0.35
            } else {
                0.0
            }
        }
        _ => {
            let pr = model.pr_interval_ms * 0.001;
            if pr < 0.02 {
                return 0.0;
            }
            let mut p = 0.0;
            for &p_t in peaks {
                p += gauss(now - (p_t - pr), P_WIDTH);
            }
            p * p_mv
        }
    }
}

/// Sawtooth flutter waves (classic in the inferior leads).
fn flutter_wave(model: &EcgModel, amp_mv: f64, now: f64) -> f64 {
    let period = 60.0 / model.atrial_rate_bpm.max(60.0);
    let phase = (now / period + 0.15) % 1.0;
    let saw = if phase < 0.5 { -phase } else { phase - 1.0 };
    saw * amp_mv
}

/// Fine chaotic baseline for atrial fibrillation (filtered deterministic noise).
fn fibrillation_wave(amp_mv: f64, now: f64) -> f64 {
    let f = 5.4 + 2.0 * (now * 0.31).sin();
    let v = (TAU * f * now).sin() * 0.5
        + (TAU * (f * 1.9 + 3.1) * now).sin() * 0.3
        + (TAU * (f * 3.3 - 6.7) * now).sin() * 0.2;
    v * amp_mv
}

/// One QRS complex, in mV, at `x` seconds from its R peak.
fn qrs_voltage(model: &EcgModel, x: f64, w: LeadWeights) -> f64 {
    let qrs_s = model.qrs_duration_ms * 0.001;
    let amp = QRS_SCALE_MV * (model.qrs_amplitude_mm.max(0.1) / 12.0);
    let wide_rhythm = model.rhythm == Rhythm::VentricularTachy
        || model.rhythm == Rhythm::Pacemaker
        || (model.rhythm == Rhythm::CompleteHeartBlock
            && model.escape_rhythm == EscapeRhythm::Ventricular);
    let (shape, mut polarity) = if wide_rhythm {
        let mut shape = wide_qrs(x, qrs_s.max(0.14));
        if model.rhythm == Rhythm::CompleteHeartBlock {
            shape *= 0.75;
        }
        // Wide beats have a blunt axis response.
        (shape, signf(w.qrs) * (0.35 + 0.65 * w.qrs.abs()))
    } else {
        (narrow_qrs(x, qrs_s), w.qrs)
    };
    if polarity.abs() < 0.20 {
        // Leads nearly perpendicular to the mean axis show a small rS.
        polarity *= 0.35;
    }
    shape * polarity * amp
}

/// The T wave belonging to the beat that peaked at `peak_t`, in mV.
fn t_voltage(model: &EcgModel, now: f64, peak_t: f64, w: LeadWeights) -> f64 {
    let qt = model.qt_interval_ms * 0.001;
    let qrs = model.qrs_duration_ms * 0.001;
    let amp = T_SCALE_MV * (model.t_amplitude_mm / 3.0);
    let stretch = (qt / 0.40).clamp(0.6, 1.7);
    if model.rhythm == Rhythm::VentricularTachy || model.rhythm == Rhythm::Pacemaker {
        // Broad, discordant T waves follow wide complexes.
        let disc = if w.qrs.abs() > 0.02 { -signf(w.qrs) } else { 1.0 };
        return gauss(now - (peak_t + 0.33), 0.075 * stretch) * disc * amp * 1.4;
    }
    let t_sign = if w.t.abs() > 0.02 { signf(w.t) } else { 1.0 };
    let offset = (qt - 0.34 * qrs).max(0.17);
    t_wave(now - peak_t - offset, stretch) * t_sign * w.t.abs() * amp
}

/// ST-segment offset (mV): a smooth plateau from the J point into the T wave.
fn st_voltage(
    model: &EcgModel,
    lead: usize,
    now: f64,
    peak_t: f64,
    w: LeadWeights,
) -> f64 {
    let lead_offset = model.st_offsets_mm[lead.min(model.st_offsets_mm.len() - 1)];
    let mut global_offset = 0.0;
    if model.st_elevation_mm.abs() > 0.001 {
        match model.st_polarity {
            StPolarity::Concordant => global_offset = model.st_elevation_mm * w.t,
            StPolarity::Discordant => {
                global_offset = -model.st_elevation_mm * signf(w.qrs) * w.t.abs()
            }
            StPolarity::AllElevated => global_offset = model.st_elevation_mm,
        }
    }
    let total_mm = lead_offset + global_offset;
    if total_mm.abs() < 0.001 {
        return 0.0;
    }
    let j_point = peak_t + model.qrs_duration_ms * 0.001 * 0.5;
    let t_end = peak_t + model.qt_interval_ms * 0.001 - 0.075;
    let x = now - j_point;
    if x < 0.0 {
        return 0.0;
    }
    let ramp = (x / 0.03).clamp(0.0, 1.0);
    let fade = ((t_end - now) / 0.05).clamp(0.0, 1.0);
    total_mm * 0.1 * ramp * fade
}

/// Pacing spike (~3 ms wide) at `at_t`, in mV, largest in the inferior leads
/// where a right-ventricular pacing lead is usually seen.
fn spike_voltage(now: f64, at_t: f64, lead: usize) -> f64 {
    let x = now - at_t;
    if x.abs() > 0.008 {
        return 0.0;
    }
    let amp_scale = if lead == 1 || lead == 2 || lead == 5 { 1.0 } else { 0.55 };
    2.2 * amp_scale * gauss(x, 0.0015)
}

// ---------------------------------------------------------------------------
// Noise (deterministic pseudo-random, stable while scrubbing)
// ---------------------------------------------------------------------------

fn noise(model: &EcgModel, lead: usize, now: f64) -> f64 {
    let mut v = 0.0;
    if model.muscle_tremor > 0.001 {
        let seed = lead as f64 * 7.31;
        let mut n = 0.0;
        for k in 0..4 {
            let f = 17.0 + k as f64 * 11.0 + 5.0 * (k as f64 * 2.3 + seed).sin();
            n += (TAU * f * now + seed * (k + 1) as f64).sin()
                * (0.6 - 0.1 * k as f64);
        }
        v += n * 0.02 * model.muscle_tremor;
    }
    if model.powerline_noise > 0.001 {
        v += (TAU * 50.0 * now + lead as f64).sin() * 0.012 * model.powerline_noise;
    }
    if model.baseline_wander > 0.001 {
        v += (TAU * 0.28 * now + lead as f64 * 0.4).sin() * 0.08 * model.baseline_wander;
    }
    v
}

// ---------------------------------------------------------------------------
// Main entry points
// ---------------------------------------------------------------------------

/// Coarse ventricular fibrillation: smooth, wandering, irregular waves.
fn vfib_voltage(model: &EcgModel, lead: usize, now: f64) -> f64 {
    let lead_f = lead as f64;
    let amp = 0.18 * (1.0 + 0.5 * (now * 0.9 + lead_f * 0.7).sin());
    let f1 = 3.1 + 0.5 * (now * 0.43).sin();
    let f2 = 5.7 + 0.7 * (now * 0.61 + 1.3).sin();
    let f3 = 8.3 + 1.1 * (now * 0.29 + 2.1).sin();
    let mut v = (TAU * f1 * now + lead_f).sin() * amp;
    v += (TAU * f2 * now + lead_f * 1.7).sin() * amp * 0.6;
    v += (TAU * f3 * now + lead_f * 2.3).sin() * amp * 0.35;
    v + noise(model, lead, now)
}

/// Sample `lead` at monitor time `now` (seconds). `peaks` is the ventricular
/// R-peak timeline produced by [build_timeline].
pub fn sample_voltage(model: &EcgModel, lead: usize, now: f64, peaks: &[f64]) -> f64 {
    let lead = lead.min(11);
    if model.rhythm == Rhythm::Asystole {
        return noise(model, lead, now) * 0.4;
    }
    if model.rhythm == Rhythm::VentricularFib {
        return vfib_voltage(model, lead, now);
    }
    let w = lead_weights(model, lead);
    let half_width = beat_half_width(model);
    let mut v = 0.0;
    // Beats superpose (everything is a sum of localised waves), so sample every
    // peak in the window — not just the most recent one.
    for &peak in peaks {
        let x = now - peak;
        // Every wave is localised; skip beats too far past or far ahead.
        if x > half_width || x < -(half_width + 0.5) {
            continue;
        }
        v += qrs_voltage(model, x, w);
        v += t_voltage(model, now, peak, w);
        v += st_voltage(model, lead, now, peak, w);
        if model.rhythm == Rhythm::Pacemaker {
            v += spike_voltage(now, peak, lead);
            if model.pacer_atrial_capture {
                v += spike_voltage(now, peak - model.pr_interval_ms * 0.001, lead) * 0.45;
            }
        }
    }
    v += p_activity(model, now, w, peaks);
    v += noise(model, lead, now);
    v
}

/// Sample lead II at monitor time `now`, for audio and beat detection.
pub fn sample_lead_ii(model: &EcgModel, now: f64, peaks: &[f64]) -> f64 {
    sample_voltage(model, Lead::II, now, peaks)
}

#[cfg(test)]
mod smoke {
    use super::*;
    use crate::model::EcgModel;

    #[test]
    fn sinus_nsr_renders_somewhere() {
        let model = EcgModel::default();
        let peaks = build_timeline(&model, 5.0, 2.0, 3.0, 0.0);
        assert!(!peaks.is_empty());
        let v = sample_voltage(&model, Lead::II, 5.0, &peaks);
        assert!(v.is_finite());
    }
}
