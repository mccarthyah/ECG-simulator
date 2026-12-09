//! ecg-core: deterministic 12-lead ECG model, synthesiser and bundled example
//! recordings — a 1:1 port of the Godot `EcgModel` / `EcgSynth` /
//! `RhythmPresets` GDScript classes. See `docs/RUST-WINDOWS.md`.
//!
//! Voltages are in millivolts; paper is 10 mm/mV at 25 mm/s by default.
//! Angles are frontal-plane degrees: 0 = lead I, 60 = lead II, 90 = aVF.

pub mod examples;
pub mod model;
pub mod presets;
pub mod synth;

pub use examples::{ExampleLibrary, ExampleRecord};
pub use model::{EcgModel, EscapeRhythm, Rhythm, StPolarity, LEAD_NAMES};
pub use presets::{apply_preset, Preset, GROUP_ORDER, LIST};
pub use synth::{
    build_timeline, lead_weights, last_beat, next_beat, sample_lead_ii, sample_voltage, Lead,
};
