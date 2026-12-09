//! Parameters that fully describe a simulated 12-lead ECG.
//! Port of src/ecg/ecg_model.gd — keep the two in lockstep.

/// Frontal-plane lead index (0 = I … 5 = aVF, 6 = V1 … 11 = V6).
pub const LEAD_NAMES: [&str; 12] = [
    "I", "II", "III", "aVR", "aVL", "aVF", "V1", "V2", "V3", "V4", "V5", "V6",
];

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Rhythm {
    Nsr,
    SinusBrady,
    SinusTachy,
    SinusArrhythmia,
    AtrialFlutter,
    AtrialFib,
    Svt,
    CompleteHeartBlock,
    Pacemaker,
    VentricularTachy,
    VentricularFib,
    Asystole,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum EscapeRhythm {
    Junctional,
    Ventricular,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum StPolarity {
    Concordant,
    Discordant,
    AllElevated,
}

#[derive(Clone, Debug)]
pub struct EcgModel {
    pub rhythm: Rhythm,
    pub bpm: f64,
    pub irregular_rhythm: bool,
    pub rhythm_variability: f64,
    pub atrial_rate_bpm: f64,
    pub flutter_conduction: i64,
    pub escape_rhythm: EscapeRhythm,
    pub pacer_atrial_capture: bool,
    pub pr_interval_ms: f64,
    pub qrs_duration_ms: f64,
    pub qt_interval_ms: f64,
    pub p_axis_deg: f64,
    pub qrs_axis_deg: f64,
    pub t_axis_deg: f64,
    pub p_amplitude_mm: f64,
    pub qrs_amplitude_mm: f64,
    pub t_amplitude_mm: f64,
    pub st_elevation_mm: f64,
    pub st_polarity: StPolarity,
    pub st_offsets_mm: [f64; 12],
    pub muscle_tremor: f64,
    pub baseline_wander: f64,
    pub powerline_noise: f64,
    pub paper_speed_mm_s: f64,
    pub gain_mm_per_mv: f64,
    pub preset_name: String,
    pub preset_description: String,
}

impl Default for EcgModel {
    fn default() -> Self {
        EcgModel {
            rhythm: Rhythm::Nsr,
            bpm: 72.0,
            irregular_rhythm: false,
            rhythm_variability: 0.12,
            atrial_rate_bpm: 300.0,
            flutter_conduction: 4,
            escape_rhythm: EscapeRhythm::Junctional,
            pacer_atrial_capture: true,
            pr_interval_ms: 160.0,
            qrs_duration_ms: 90.0,
            qt_interval_ms: 400.0,
            p_axis_deg: 60.0,
            qrs_axis_deg: 60.0,
            t_axis_deg: 45.0,
            p_amplitude_mm: 1.5,
            qrs_amplitude_mm: 12.0,
            t_amplitude_mm: 3.0,
            st_elevation_mm: 0.0,
            st_polarity: StPolarity::Concordant,
            st_offsets_mm: [0.0; 12],
            muscle_tremor: 0.0,
            baseline_wander: 0.0,
            powerline_noise: 0.0,
            paper_speed_mm_s: 25.0,
            gain_mm_per_mv: 10.0,
            preset_name: "Normal sinus rhythm".to_string(),
            preset_description:
                "Sinus rhythm, 72 bpm, normal axis and intervals.".to_string(),
        }
    }
}

impl EcgModel {
    pub fn has_ventricular_beats(&self) -> bool {
        self.rhythm != Rhythm::VentricularFib && self.rhythm != Rhythm::Asystole
    }

    pub fn has_p_waves(&self) -> bool {
        match self.rhythm {
            Rhythm::Nsr | Rhythm::SinusBrady | Rhythm::SinusTachy | Rhythm::SinusArrhythmia => {
                self.pr_interval_ms > 20.0
            }
            Rhythm::Svt => true,
            Rhythm::Pacemaker => self.pacer_atrial_capture,
            _ => false,
        }
    }

    /// QTc with Bazett's formula: QTc = QT / sqrt(RR in seconds).
    pub fn qtc_ms(&self) -> f64 {
        let rr_s = 60.0 / self.bpm.max(1.0);
        self.qt_interval_ms / rr_s.sqrt()
    }

    /// Effective ventricular rate (0 for VF / asystole).
    pub fn effective_bpm(&self) -> f64 {
        match self.rhythm {
            Rhythm::VentricularFib | Rhythm::Asystole => 0.0,
            _ => self.bpm,
        }
    }
}
