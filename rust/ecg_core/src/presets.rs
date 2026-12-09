//! Named rhythm presets. Port of src/ecg/rhythm_presets.gd.
//! Applying a preset first resets the model to a sane sinus baseline so
//! presets are independent of whatever was set before.

use crate::model::{EcgModel, EscapeRhythm, Rhythm, StPolarity};

#[derive(Clone, Copy, Debug)]
pub struct Preset {
    pub id: &'static str,
    pub name: &'static str,
    pub group: &'static str,
}

pub const LIST: [Preset; 12] = [
    Preset { id: "nsr", name: "Normal sinus rhythm", group: "Sinus rhythm" },
    Preset { id: "brady", name: "Sinus bradycardia", group: "Sinus rhythm" },
    Preset { id: "tachy", name: "Sinus tachycardia", group: "Sinus rhythm" },
    Preset { id: "arrhy", name: "Sinus arrhythmia", group: "Sinus rhythm" },
    Preset { id: "flutter", name: "Atrial flutter", group: "Atrial arrhythmia" },
    Preset { id: "afib", name: "Atrial fibrillation", group: "Atrial arrhythmia" },
    Preset { id: "svt", name: "Supraventricular tachycardia", group: "Atrial arrhythmia" },
    Preset { id: "chb", name: "Complete heart block", group: "Conduction" },
    Preset { id: "paced", name: "Pacemaker rhythm", group: "Conduction" },
    Preset { id: "vt", name: "Ventricular tachycardia", group: "Ventricular" },
    Preset { id: "vfib", name: "Ventricular fibrillation", group: "Ventricular" },
    Preset { id: "asystole", name: "Asystole", group: "Arrest" },
];

pub const GROUP_ORDER: [&str; 5] =
    ["Sinus rhythm", "Atrial arrhythmia", "Conduction", "Ventricular", "Arrest"];

fn describe(model: &mut EcgModel, name: &str, description: &str) {
    model.preset_name = name.to_string();
    model.preset_description = description.to_string();
}

fn baseline(model: &mut EcgModel) {
    model.rhythm = Rhythm::Nsr;
    model.bpm = 72.0;
    model.irregular_rhythm = false;
    model.rhythm_variability = 0.12;
    model.atrial_rate_bpm = 300.0;
    model.flutter_conduction = 4;
    model.escape_rhythm = EscapeRhythm::Junctional;
    model.pacer_atrial_capture = true;
    model.pr_interval_ms = 160.0;
    model.qrs_duration_ms = 90.0;
    model.qt_interval_ms = 400.0;
    model.p_axis_deg = 60.0;
    model.qrs_axis_deg = 60.0;
    model.t_axis_deg = 45.0;
    model.p_amplitude_mm = 1.5;
    model.qrs_amplitude_mm = 12.0;
    model.t_amplitude_mm = 3.0;
    model.st_elevation_mm = 0.0;
    model.st_polarity = StPolarity::Concordant;
    model.st_offsets_mm = [0.0; 12];
    model.muscle_tremor = 0.0;
    model.baseline_wander = 0.0;
    model.powerline_noise = 0.0;
}

/// Apply the preset named `id`. Unknown ids fall back to NSR.
pub fn apply_preset(model: &mut EcgModel, id: &str) {
    baseline(model);
    match id {
        "nsr" => describe(
            model,
            "Normal sinus rhythm",
            "Rate 72 bpm. Normal axis, intervals and amplitudes.",
        ),
        "brady" => {
            model.rhythm = Rhythm::SinusBrady;
            model.bpm = 46.0;
            describe(
                model,
                "Sinus bradycardia",
                "Sinus rhythm below 60 bpm. Long R-R intervals, QT may lengthen.",
            );
        }
        "tachy" => {
            model.rhythm = Rhythm::SinusTachy;
            model.bpm = 128.0;
            model.pr_interval_ms = 140.0;
            model.qt_interval_ms = 300.0;
            model.p_amplitude_mm = 1.8;
            describe(
                model,
                "Sinus tachycardia",
                "Sinus rhythm above 100 bpm. Shortened R-R and QT intervals.",
            );
        }
        "arrhy" => {
            model.rhythm = Rhythm::SinusArrhythmia;
            model.bpm = 68.0;
            model.irregular_rhythm = true;
            model.rhythm_variability = 0.18;
            describe(
                model,
                "Sinus arrhythmia",
                "Normal sinus beats with respiratory variation in R-R interval.",
            );
        }
        "flutter" => {
            model.rhythm = Rhythm::AtrialFlutter;
            model.bpm = 75.0;
            model.atrial_rate_bpm = 300.0;
            model.flutter_conduction = 4;
            model.p_amplitude_mm = 2.2;
            model.qrs_amplitude_mm = 11.0;
            model.p_axis_deg = 90.0;
            describe(
                model,
                "Atrial flutter",
                "Sawtooth flutter waves at 300 bpm with 4:1 conduction (ventricular rate 75).",
            );
        }
        "afib" => {
            model.rhythm = Rhythm::AtrialFib;
            model.bpm = 96.0;
            model.irregular_rhythm = true;
            model.rhythm_variability = 0.22;
            model.p_amplitude_mm = 0.0;
            model.qrs_amplitude_mm = 10.0;
            model.baseline_wander = 0.25;
            describe(
                model,
                "Atrial fibrillation",
                "No P waves, fine fibrillatory baseline and an irregularly irregular R-R interval.",
            );
        }
        "svt" => {
            model.rhythm = Rhythm::Svt;
            model.bpm = 176.0;
            model.p_amplitude_mm = 0.0;
            model.pr_interval_ms = 90.0;
            model.qrs_duration_ms = 80.0;
            model.qt_interval_ms = 270.0;
            model.qrs_amplitude_mm = 9.0;
            describe(
                model,
                "Supraventricular tachycardia",
                "Narrow-complex tachycardia at 176 bpm; P waves are hidden in the T waves.",
            );
        }
        "chb" => {
            model.rhythm = Rhythm::CompleteHeartBlock;
            model.bpm = 42.0;
            model.atrial_rate_bpm = 78.0;
            model.escape_rhythm = EscapeRhythm::Junctional;
            model.qrs_duration_ms = 96.0;
            model.qt_interval_ms = 480.0;
            model.p_amplitude_mm = 1.6;
            describe(
                model,
                "Complete heart block",
                "P waves march independently at 78 bpm; a junctional escape rhythm drives the ventricles at 42 bpm.",
            );
        }
        "paced" => {
            model.rhythm = Rhythm::Pacemaker;
            model.bpm = 70.0;
            model.pacer_atrial_capture = true;
            model.pr_interval_ms = 160.0;
            model.qrs_duration_ms = 150.0;
            model.qt_interval_ms = 460.0;
            model.qrs_amplitude_mm = 11.0;
            model.qrs_axis_deg = -30.0;
            model.t_axis_deg = 90.0;
            describe(
                model,
                "Pacemaker rhythm",
                "A-V sequential pacing: atrial and ventricular pacing spikes precede each beat.",
            );
        }
        "vt" => {
            model.rhythm = Rhythm::VentricularTachy;
            model.bpm = 188.0;
            model.qrs_duration_ms = 150.0;
            model.qt_interval_ms = 340.0;
            model.qrs_amplitude_mm = 14.0;
            model.qrs_axis_deg = -55.0;
            model.t_axis_deg = 120.0;
            model.p_amplitude_mm = 0.0;
            describe(
                model,
                "Ventricular tachycardia",
                "Wide-complex tachycardia at 188 bpm with a left axis and dissociated P waves.",
            );
        }
        "vfib" => {
            model.rhythm = Rhythm::VentricularFib;
            model.bpm = 300.0;
            model.qrs_amplitude_mm = 6.0;
            model.p_amplitude_mm = 0.0;
            model.muscle_tremor = 0.15;
            describe(
                model,
                "Ventricular fibrillation",
                "Chaotic coarse fibrillation: no identifiable QRS complexes, no palpable pulse.",
            );
        }
        "asystole" => {
            model.rhythm = Rhythm::Asystole;
            model.bpm = 0.0;
            model.p_amplitude_mm = 0.0;
            model.qrs_amplitude_mm = 0.0;
            model.t_amplitude_mm = 0.0;
            model.baseline_wander = 0.3;
            describe(model, "Asystole", "No electrical activity: flat line with baseline drift only.");
        }
        _ => describe(
            model,
            "Normal sinus rhythm",
            "Rate 72 bpm. Normal axis, intervals and amplitudes.",
        ),
    }
}
