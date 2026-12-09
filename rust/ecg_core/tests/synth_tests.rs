//! Headless self-tests for the ECG synthesiser.
//! Port of tools/ci/run_tests.gd — keep the checks identical so the Rust
//! build is held to the same behavioural bar as the Godot build.

use ecg_core::{
    apply_preset, build_timeline, lead_weights, last_beat, next_beat, sample_voltage,
    EcgModel, Lead, LIST, Rhythm,
};

fn approx(a: f64, b: f64, tolerance: f64) -> bool {
    (a - b).abs() <= tolerance
}

#[test]
fn model_defaults() {
    let model = EcgModel::default();
    assert!(model.has_ventricular_beats(), "NSR produces ventricular beats");
    assert!(model.has_p_waves(), "NSR produces P waves");
    // Bazett: QTc = QT / sqrt(RR in seconds). 400 ms at 72 bpm -> 438 ms.
    assert!(
        approx(model.qtc_ms(), 400.0 / (60.0f64 / 72.0).sqrt(), 2.0),
        "QTc of 400 ms at 72 bpm is ~438 ms (Bazett)"
    );
    let mut model = EcgModel::default();
    apply_preset(&mut model, "nsr");
    assert_eq!(model.preset_name, "Normal sinus rhythm");
}

#[test]
fn presets_set_rhythm() {
    let expected: [(&str, Rhythm); 12] = [
        ("nsr", Rhythm::Nsr),
        ("brady", Rhythm::SinusBrady),
        ("tachy", Rhythm::SinusTachy),
        ("arrhy", Rhythm::SinusArrhythmia),
        ("flutter", Rhythm::AtrialFlutter),
        ("afib", Rhythm::AtrialFib),
        ("svt", Rhythm::Svt),
        ("chb", Rhythm::CompleteHeartBlock),
        ("paced", Rhythm::Pacemaker),
        ("vt", Rhythm::VentricularTachy),
        ("vfib", Rhythm::VentricularFib),
        ("asystole", Rhythm::Asystole),
    ];
    let mut model = EcgModel::default();
    for (id, rhythm) in expected {
        apply_preset(&mut model, id);
        assert_eq!(model.rhythm, rhythm, "preset {id} sets rhythm");
        assert!(!model.preset_name.is_empty(), "preset {id} has a name");
        assert!(
            !model.preset_description.is_empty(),
            "preset {id} has a description"
        );
    }
    apply_preset(&mut model, "unknown_preset_xyz");
    assert_eq!(model.rhythm, Rhythm::Nsr, "unknown preset falls back to NSR");
}

#[test]
fn timeline() {
    let mut model = EcgModel::default();
    model.bpm = 72.0;
    let peaks = build_timeline(&model, 10.0, 0.0, 5.0, 0.0);
    assert!(peaks.len() >= 6 && peaks.len() <= 8, "~5 beats in 5 s");
    let rr = peaks[1] - peaks[0];
    assert!(approx(rr, 60.0 / 72.0, 0.001), "R-R matches 72 bpm");
    assert!(last_beat(&peaks, 10.0) <= 10.0, "last beat is not in the future");
    assert!(next_beat(&peaks, 9.0) > 9.0, "next beat is in the future");

    // Irregular rhythms must produce varying intervals.
    model.rhythm = Rhythm::AtrialFib;
    model.irregular_rhythm = true;
    let fib = build_timeline(&model, 20.0, 0.0, 10.0, 0.0);
    assert!(fib.len() > 5, "AF produces a beat timeline");
    let mut min_rr = 100.0f64;
    let mut max_rr = 0.0f64;
    for i in 1..fib.len() {
        let delta = fib[i] - fib[i - 1];
        min_rr = min_rr.min(delta);
        max_rr = max_rr.max(delta);
    }
    assert!(max_rr - min_rr > 0.05, "AF R-R intervals vary");
}

#[test]
fn waveform_shape() {
    let model = EcgModel::default();
    let peaks = build_timeline(&model, 5.0, 0.0, 2.0, 0.0);
    let last = last_beat(&peaks, 5.0);
    let peak_mv = sample_voltage(&model, Lead::II, last, &peaks);
    assert!(peak_mv > 0.5, "lead II R wave exceeds 0.5 mV");
    // T wave should be upright in lead II for a normal axis.
    let t_mv = sample_voltage(&model, Lead::II, last + 0.28, &peaks);
    assert!(t_mv > 0.02, "lead II T wave is positive");
    // P wave roughly 160 ms before the R peak.
    let p_mv = sample_voltage(&model, Lead::II, last - 0.16, &peaks);
    assert!(p_mv > 0.01, "lead II P wave is positive");
    // The signal is continuous: no jump much larger than the R wave.
    let mut previous = sample_voltage(&model, 1, last - 0.2, &peaks);
    let mut max_step = 0.0f64;
    let mut t = last - 0.2;
    while t < last + 0.6 {
        let v = sample_voltage(&model, 1, t, &peaks);
        max_step = max_step.max((v - previous).abs());
        previous = v;
        t += 0.002;
    }
    eprintln!("    max step {max_step:.3}");
    assert!(max_step < 0.6, "waveform has no discontinuities");
    // aVR should be negative in normal sinus rhythm.
    let avr = sample_voltage(&model, Lead::AVR, last, &peaks);
    assert!(avr < 0.0, "aVR QRS is negative in normal sinus rhythm");
}

#[test]
fn axes() {
    let mut model = EcgModel::default();
    model.qrs_axis_deg = -60.0;
    let w = lead_weights(&model, Lead::I);
    assert!(w.qrs > 0.4, "left axis: lead I is positive");
    let w = lead_weights(&model, Lead::AVF);
    assert!(w.qrs < -0.4, "left axis: aVF is negative");
    model.qrs_axis_deg = 120.0;
    let w = lead_weights(&model, Lead::III);
    assert!(w.qrs > 0.9, "right axis: lead III is strongly positive");
    let w = lead_weights(&model, Lead::I);
    assert!(w.qrs < 0.0, "right axis: lead I flips negative");
}

#[test]
fn noise_determinism() {
    let mut a = EcgModel::default();
    let mut b = EcgModel::default();
    a.muscle_tremor = 0.8;
    b.muscle_tremor = 0.8;
    let peaks = build_timeline(&a, 3.0, 0.0, 2.0, 0.0);
    let va = sample_voltage(&a, 2, 3.1234, &peaks);
    let vb = sample_voltage(&b, 2, 3.1234, &peaks);
    assert!(approx(va, vb, 0.000_001), "noise is deterministic");
    assert!(
        (sample_voltage(&a, 2, 3.5, &peaks) - sample_voltage(&a, 2, 3.5, &peaks)).abs()
            < 0.000_001,
        "sampling is repeatable"
    );
}

#[test]
fn lead_relationships() {
    let mut model = EcgModel::default();
    apply_preset(&mut model, "nsr");
    // Einthoven: II = I + III at any instant.
    let peaks = build_timeline(&model, 8.0, 0.0, 2.0, 0.0);
    let last = last_beat(&peaks, 8.0);
    let mut t = last;
    let mut err = 0.0f64;
    while t < last + 0.4 {
        let lead_1 = sample_voltage(&model, 0, t, &peaks);
        let lead_2 = sample_voltage(&model, 1, t, &peaks);
        let lead_3 = sample_voltage(&model, 2, t, &peaks);
        err = err.max((lead_2 - (lead_1 + lead_3)).abs());
        t += 0.004;
    }
    assert!(err < 0.05, "Einthoven: II = I + III (max err {err:.3} mV)");
    // V1 rS and V5/V6 dominant R: R-wave progression.
    let v1 = sample_voltage(&model, 6, last, &peaks);
    let v6 = sample_voltage(&model, 11, last, &peaks);
    assert!(v1.abs() < 0.35, "V1 has a small R wave");
    assert!(v6 > 0.25, "V6 has a tall R wave");
}

#[test]
fn all_rhythms_render() {
    let mut model = EcgModel::default();
    for item in LIST {
        apply_preset(&mut model, item.id);
        let peaks = build_timeline(&model, 12.0, 0.0, 4.0, 0.0);
        let mut total = 0.0f64;
        let mut samples = 0u64;
        let mut t = 8.0f64;
        while t < 12.0 {
            for lead in 0..12 {
                let v = sample_voltage(&model, lead, t, &peaks);
                assert!(v.is_finite(), "{} lead {lead} is finite", item.id);
                total += v.abs();
                samples += 1;
            }
            t += 0.05;
        }
        let mean = total / samples.max(1) as f64;
        if item.id == "asystole" {
            assert!(mean < 0.05, "asystole is nearly flat (mean {mean:.3})");
        } else {
            assert!(mean > 0.005, "{} produces signal (mean {mean:.3})", item.id);
        }
    }
}

#[test]
fn bundled_examples_load() {
    let lib = ecg_core::ExampleLibrary::load();
    assert!(lib.ok, "examples load: {}", lib.error);
    assert_eq!(lib.records.len(), 20, "20 bundled excerpts");
    for record in &lib.records {
        assert_eq!(record.leads.len(), 12);
        assert_eq!(record.leads[0].len(), 1000);
        assert!(record.leads[0].iter().all(|v| v.is_finite()));
        // DC-centred per lead at load time.
        let mean: f64 = record.leads[0].iter().sum::<f64>() / 1000.0;
        assert!(mean.abs() < 1e-9, "lead DC component removed");
        assert!(!record.attribution.is_empty(), "CC BY 4.0 attribution present");
    }
    // Grouping covers every record exactly once.
    let grouped = lib.grouped();
    let total: usize = grouped.iter().map(|g| g.record_indices.len()).sum();
    assert_eq!(total, lib.records.len());
}
