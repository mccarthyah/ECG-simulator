//! ECG Simulator — native (Windows / Linux / macOS) build in Rust.
//! A feature-for-feature mirror of the Godot 4 app: deterministic analytic
//! synthesiser, 12-lead overview + rhythm strip, PTB-XL real-patient examples,
//! synthesised lub-dub heart sounds. See docs/RUST-WINDOWS.md.

mod audio;
mod monitor;

use audio::HeartAudio;
use ecg_core::{
    apply_preset, build_timeline, last_beat, EcgModel, ExampleLibrary, ExampleRecord, Rhythm,
    GROUP_ORDER, LEAD_NAMES, LIST,
};
use egui::{Color32, RichText, Vec2};

const PANEL_BG: Color32 = Color32::from_rgb(14, 21, 31);
const TEXT: Color32 = Color32::from_rgb(232, 238, 246);
const TEXT_DIM: Color32 = Color32::from_rgb(163, 177, 198);
const TEXT_FAINT: Color32 = Color32::from_rgb(107, 125, 151);
const CYAN: Color32 = Color32::from_rgb(125, 211, 252);
const WARN: Color32 = Color32::from_rgb(251, 191, 36);

fn main() -> eframe::Result<()> {
    let options = eframe::NativeOptions {
        viewport: egui::ViewportBuilder::default()
            .with_title("ECG Simulator — 12-lead · educational")
            .with_inner_size([1480.0, 940.0])
            .with_min_inner_size([900.0, 620.0]),
        ..Default::default()
    };
    eframe::run_native(
        "ecg-sim-windows",
        options,
        Box::new(|cc| Ok(Box::new(EcgApp::new(cc)))),
    )
}

struct EcgApp {
    model: EcgModel,
    preset_id: String,
    /// Some(id) when a real patient example is displayed, None for synthetic.
    example_id: Option<String>,
    examples: ExampleLibrary,
    sim_time: f64,
    running: bool,
    sound_on: bool,
    selected_lead: usize,
    focus_lead: bool,
    show_controls: bool,
    audio: Option<HeartAudio>,
    last_sound_beat: f64,
}

impl EcgApp {
    fn new(cc: &eframe::CreationContext<'_>) -> Self {
        let mut visuals = egui::Visuals::dark();
        visuals.panel_fill = PANEL_BG;
        visuals.extreme_bg_color = Color32::from_rgb(7, 12, 18);
        visuals.faint_bg_color = Color32::from_rgb(17, 26, 38);
        cc.egui_ctx.set_visuals(visuals);

        let mut model = EcgModel::default();
        apply_preset(&mut model, "nsr");
        EcgApp {
            model,
            preset_id: "nsr".to_string(),
            example_id: None,
            examples: ExampleLibrary::load(),
            sim_time: 0.0,
            running: true,
            sound_on: true,
            selected_lead: 1,
            focus_lead: false,
            show_controls: true,
            audio: HeartAudio::new(),
            last_sound_beat: f64::NEG_INFINITY,
        }
    }

    fn active_example(&self) -> Option<&ExampleRecord> {
        self.example_id.as_deref().and_then(|id| self.examples.by_id(id))
    }

    fn set_preset(&mut self, id: &str) {
        self.example_id = None;
        self.preset_id = id.to_string();
        apply_preset(&mut self.model, id);
        self.sim_time = 0.0;
        self.last_sound_beat = f64::NEG_INFINITY;
    }

    fn set_example(&mut self, id: Option<&str>) {
        self.example_id = id.map(str::to_string);
        self.preset_id = String::new();
        self.sim_time = 0.0;
        self.last_sound_beat = f64::NEG_INFINITY;
    }

    fn reset_parameters(&mut self) {
        self.example_id = None;
        let preset = if self.preset_id.is_empty() {
            "nsr".to_string()
        } else {
            self.preset_id.clone()
        };
        self.preset_id = preset.clone();
        apply_preset(&mut self.model, &preset);
        self.sim_time = 0.0;
        self.last_sound_beat = f64::NEG_INFINITY;
    }

    fn advance(&mut self, delta: f64) {
        if self.running {
            self.sim_time += delta.clamp(0.0, 0.1);
        }
        // Lub-dub on each beat (synthetic rhythms only — a real recording has
        // no model rhythm to track).
        if self.running
            && self.sound_on
            && self.example_id.is_none()
            && self.model.has_ventricular_beats()
        {
            if let Some(audio) = &self.audio {
                let peaks = build_timeline(&self.model, self.sim_time, 0.05, 0.25, 0.0);
                let last = last_beat(&peaks, self.sim_time);
                if last.is_finite() && last > self.last_sound_beat && self.sim_time - last < 0.05 {
                    self.last_sound_beat = last;
                    audio.lub_dub();
                }
            }
        }
    }

    fn heart_rate_text(&self) -> String {
        if self.example_id.is_some() {
            return "--".to_string();
        }
        match self.model.rhythm {
            Rhythm::VentricularFib | Rhythm::Asystole => "--".to_string(),
            _ => format!("{:.0}", self.model.bpm),
        }
    }

    fn rhythm_name(&self) -> String {
        match self.active_example() {
            Some(record) => format!("PTB-XL · {} · #{}", record.group, record.record_id),
            None => self.model.preset_name.clone(),
        }
    }

    fn description(&self) -> String {
        match self.active_example() {
            Some(record) => {
                format!("Real patient recording (PTB-XL, CC BY 4.0). {}", record.scp_summary())
            }
            None => self.model.preset_description.clone(),
        }
    }

    /// Seconds since the last R peak (for the header pulse dot), or None.
    fn beat_flash(&self) -> Option<f64> {
        if self.example_id.is_some() || !self.model.has_ventricular_beats() {
            return None;
        }
        let peaks = build_timeline(&self.model, self.sim_time, 0.1, 0.1, 0.0);
        let last = last_beat(&peaks, self.sim_time);
        if last.is_finite() {
            Some(self.sim_time - last)
        } else {
            None
        }
    }

    fn vital(ui: &mut egui::Ui, caption: &str, value: &str, unit: &str, value_size: f32) {
        ui.vertical(|ui| {
            ui.label(RichText::new(caption).size(15.0).color(TEXT_FAINT));
            ui.horizontal(|ui| {
                ui.spacing_mut().item_spacing = Vec2::new(3.0, 0.0);
                ui.label(RichText::new(value).size(value_size).color(TEXT).monospace());
                ui.label(RichText::new(unit).size(16.0).color(TEXT_FAINT));
            });
        });
    }

    fn header_ui(&mut self, ui: &mut egui::Ui) {
        ui.spacing_mut().item_spacing = Vec2::new(12.0, 6.0);
        ui.horizontal(|ui| {
            // Identity.
            ui.vertical(|ui| {
                ui.spacing_mut().item_spacing = Vec2::new(0.0, 0.0);
                ui.label(RichText::new("ECG SIMULATOR").size(25.0).strong().color(TEXT));
                ui.label(RichText::new("12-lead · educational").size(16.0).color(TEXT_FAINT));
            });
            ui.separator();

            // Pulse dot (custom paint, 40x40).
            let flash = self.beat_flash();
            let (dot_rect, _dot_response) =
                ui.allocate_exact_size(Vec2::new(40.0, 40.0), egui::Sense::hover());
            {
                let pulse = flash.map(|t| (1.0 - t * 3.2).max(0.0)).unwrap_or(0.0) as f32;
                let painter = ui.painter_at(dot_rect);
                let center = dot_rect.center();
                if pulse > 0.0 {
                    painter.circle_filled(
                        center,
                        10.0 + 7.0 * pulse,
                        Color32::from_rgba_unmultiplied(61, 220, 151, (36.0 * pulse) as u8),
                    );
                }
                painter.circle_filled(
                    center,
                    10.0,
                    Color32::from_rgba_unmultiplied(61, 220, 151, (115.0 + 140.0 * pulse) as u8),
                );
            }

            ui.vertical(|ui| {
                ui.spacing_mut().item_spacing = Vec2::new(0.0, 0.0);
                ui.label(RichText::new("RHYTHM").size(12.0).color(TEXT_FAINT));
                ui.label(RichText::new(self.rhythm_name()).size(22.0).strong().color(TEXT));
            });
            ui.separator();

            Self::vital(ui, "HEART RATE", &self.heart_rate_text(), "bpm", 38.0);
            let qtc = if self.example_id.is_some() {
                "--".to_string()
            } else {
                format!("{:.0}", self.model.qtc_ms())
            };
            let pr = if self.example_id.is_some() {
                "--".to_string()
            } else {
                format!("{:.0}", self.model.pr_interval_ms)
            };
            Self::vital(ui, "QTc", &qtc, "ms", 30.0);
            Self::vital(ui, "PR", &pr, "ms", 30.0);

            // Right-aligned transport controls.
            ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                if ui
                    .button(RichText::new("☰  Controls").size(19.0))
                    .on_hover_text("Open the control panel (C)")
                    .clicked()
                {
                    self.show_controls = !self.show_controls;
                }
                let sound_label = if self.audio.is_none() {
                    "Sound n/a"
                } else if self.sound_on {
                    "Sound on"
                } else {
                    "Sound off"
                };
                if ui
                    .button(RichText::new(sound_label).size(17.0))
                    .on_hover_text("Toggle heart-sound audio (P)")
                    .clicked()
                {
                    self.sound_on = !self.sound_on;
                }
                let play_label = if self.running { "Pause" } else { "Resume" };
                if ui
                    .button(RichText::new(play_label).size(17.0))
                    .on_hover_text("Pause or resume the trace (Space)")
                    .clicked()
                {
                    self.running = !self.running;
                }
            });
        });
    }

    fn lead_bar_ui(&mut self, ui: &mut egui::Ui) {
        ui.horizontal(|ui| {
            ui.spacing_mut().item_spacing = Vec2::new(5.0, 6.0);
            ui.label(RichText::new("LEADS").size(15.0).color(TEXT_FAINT));
            ui.add_space(4.0);
            for (i, name) in LEAD_NAMES.iter().enumerate() {
                if ui.selectable_label(self.selected_lead == i, RichText::new(*name).size(18.0)).clicked() {
                    self.selected_lead = i;
                }
            }
            ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                if ui
                    .selectable_label(self.focus_lead, RichText::new("Enlarge").size(18.0))
                    .on_hover_text("Show only the selected lead (A)")
                    .clicked()
                {
                    self.focus_lead = !self.focus_lead;
                }
            });
        });
    }

    fn slider_row(ui: &mut egui::Ui, label: &str, min: f64, max: f64, value: &mut f64) {
        ui.horizontal(|ui| {
            ui.label(RichText::new(label).size(16.0).color(TEXT_DIM));
            ui.add(egui::Slider::new(value, min..=max));
        });
    }

    fn section_heading(ui: &mut egui::Ui, text: &str) {
        ui.add_space(2.0);
        ui.label(RichText::new(text.to_uppercase()).size(13.0).strong().color(TEXT_FAINT));
    }

    fn controls_ui(&mut self, ui: &mut egui::Ui) {
        ui.set_min_width(380.0);
        egui::ScrollArea::vertical().show(ui, |ui| {
            ui.spacing_mut().item_spacing = Vec2::new(8.0, 6.0);

            // --- Rhythm presets --------------------------------------------
            Self::section_heading(ui, "Rhythm");
            ui.label(RichText::new(&self.model.preset_name).size(22.0).strong().color(TEXT));
            for group in GROUP_ORDER {
                let items: Vec<_> = LIST.iter().filter(|p| p.group == group).collect();
                if items.is_empty() {
                    continue;
                }
                ui.label(RichText::new(group).size(14.0).color(TEXT_DIM));
                egui::Grid::new(("rhythm_grid", group))
                    .num_columns(2)
                    .spacing(Vec2::new(6.0, 6.0))
                    .show(ui, |ui| {
                        for (index, preset) in items.iter().enumerate() {
                            let selected =
                                self.example_id.is_none() && self.preset_id == preset.id;
                            if ui
                                .selectable_label(
                                    selected,
                                    RichText::new(preset.name).size(15.0),
                                )
                                .on_hover_text(format!("Load preset: {}", preset.name))
                                .clicked()
                            {
                                self.set_preset(preset.id);
                            }
                            if index % 2 == 1 {
                                ui.end_row();
                            }
                        }
                    });
            }
            ui.label(RichText::new(self.description()).size(15.0).color(TEXT_FAINT));

            // --- Real patient examples (PTB-XL) ------------------------------
            Self::section_heading(ui, "Real patient ECGs — PTB-XL");
            ui.label(
                RichText::new(
                    "12-lead recordings (10 s at 100 Hz), licensed CC BY 4.0. Educational comparison only — not for diagnosis.",
                )
                .size(14.0)
                .color(TEXT_FAINT),
            );
            if ui
                .selectable_label(
                    self.example_id.is_none(),
                    RichText::new("Simulated ECG (the simulator)").size(16.0),
                )
                .clicked()
            {
                self.set_example(None);
            }
            if self.examples.ok {
                for group in self.examples.grouped() {
                    ui.label(RichText::new(&group.title).size(14.0).color(TEXT_DIM));
                    egui::Grid::new(("example_grid", &group.key))
                        .num_columns(2)
                        .spacing(Vec2::new(6.0, 6.0))
                        .show(ui, |ui| {
                            for (index, &record_index) in group.record_indices.iter().enumerate() {
                                let record = &self.examples.records[record_index];
                                let code = record
                                    .scp_codes
                                    .keys()
                                    .next()
                                    .cloned()
                                    .unwrap_or_else(|| "—".to_string());
                                let label = format!("#{} · {}", record.record_id, code);
                                let selected =
                                    self.example_id.as_deref() == Some(record.id.as_str());
                                let response = ui.selectable_label(
                                    selected,
                                    RichText::new(label).size(15.0),
                                );
                                let mut tooltip = format!(
                                    "PTB-XL #{} — SCP {}",
                                    record.record_id,
                                    record.scp_summary()
                                );
                                let demographics = record.demographics();
                                if !demographics.is_empty() {
                                    tooltip.push_str(&format!(" · {demographics}"));
                                }
                                tooltip.push_str(
                                    "\nReal patient recording, CC BY 4.0 (Wagner et al.). Educational use only.",
                                );
                                if response.on_hover_text(tooltip).clicked() {
                                    let id = record.id.clone();
                                    self.set_example(Some(&id));
                                }
                                if index % 2 == 1 {
                                    ui.end_row();
                                }
                            }
                        });
                }
                ui.label(
                    RichText::new("Wagner et al., PTB-XL 1.0.3, CC BY 4.0 · physionet.org/content/ptb-xl/1.0.3")
                        .size(12.0)
                        .color(TEXT_FAINT),
                );
                if ui
                    .button(RichText::new("Open source & licence page").size(15.0))
                    .on_hover_text("physionet.org/content/ptb-xl/1.0.3")
                    .clicked()
                {
                    ui.ctx().open_url(egui::OpenUrl::new_tab(
                        "https://physionet.org/content/ptb-xl/1.0.3/",
                    ));
                }
            } else {
                ui.label(
                    RichText::new("Example data unavailable in this build.")
                        .size(14.0)
                        .color(WARN),
                );
            }

            // --- Rate ---------------------------------------------------------
            Self::section_heading(ui, "Rate");
            Self::slider_row(ui, "Ventricular rate", 20.0, 250.0, &mut self.model.bpm);
            Self::slider_row(ui, "Atrial rate", 40.0, 360.0, &mut self.model.atrial_rate_bpm);
            Self::slider_row(ui, "Irregularity", 0.0, 0.4, &mut self.model.rhythm_variability);
            ui.label(
                RichText::new(
                    "Ventricular: 20–40 ventricular escape · 40–60 junctional escape · 60–100 normal · 140–250 VT. Atrial is used only by complete heart block (P-wave march) and atrial flutter (sawtooth): sinus/CHB ≈ 60–100, flutter ≈ 250–350.",
                )
                .size(13.0)
                .color(TEXT_FAINT),
            );

            // --- Electrical axis ----------------------------------------------
            Self::section_heading(ui, "Electrical axis");
            Self::slider_row(ui, "P wave", -180.0, 180.0, &mut self.model.p_axis_deg);
            Self::slider_row(ui, "QRS complex", -180.0, 180.0, &mut self.model.qrs_axis_deg);
            Self::slider_row(ui, "T wave", -180.0, 180.0, &mut self.model.t_axis_deg);

            // --- Intervals -----------------------------------------------------
            Self::section_heading(ui, "Intervals");
            Self::slider_row(ui, "PR interval (ms)", 80.0, 320.0, &mut self.model.pr_interval_ms);
            Self::slider_row(ui, "QRS duration (ms)", 60.0, 200.0, &mut self.model.qrs_duration_ms);
            Self::slider_row(ui, "QT interval (ms)", 250.0, 550.0, &mut self.model.qt_interval_ms);

            // --- Amplitudes ----------------------------------------------------
            Self::section_heading(ui, "Amplitudes");
            Self::slider_row(ui, "P wave (mm)", 0.0, 4.0, &mut self.model.p_amplitude_mm);
            Self::slider_row(ui, "QRS complex (mm)", 0.0, 20.0, &mut self.model.qrs_amplitude_mm);
            Self::slider_row(ui, "T wave (mm)", -4.0, 6.0, &mut self.model.t_amplitude_mm);

            // --- ST segment ------------------------------------------------------
            Self::section_heading(ui, "ST segment");
            Self::slider_row(ui, "ST shift (mm)", -4.0, 4.0, &mut self.model.st_elevation_mm);
            ui.horizontal(|ui| {
                ui.label(RichText::new("Distribution").size(15.0).color(TEXT_DIM));
                for (label, polarity) in [
                    ("Concordant", ecg_core::StPolarity::Concordant),
                    ("Discordant", ecg_core::StPolarity::Discordant),
                    ("All leads", ecg_core::StPolarity::AllElevated),
                ] {
                    if ui
                        .selectable_label(self.model.st_polarity == polarity, label)
                        .clicked()
                    {
                        self.model.st_polarity = polarity;
                    }
                }
            });
            ui.label(
                RichText::new(
                    "Concordant: elevation where the T wave is upright. Discordant: ST moves opposite the main QRS deflection.",
                )
                .size(13.0)
                .color(TEXT_FAINT),
            );

            // --- Artefacts -------------------------------------------------------
            Self::section_heading(ui, "Artefacts");
            Self::slider_row(ui, "Muscle tremor", 0.0, 1.0, &mut self.model.muscle_tremor);
            Self::slider_row(ui, "Baseline wander", 0.0, 1.0, &mut self.model.baseline_wander);
            Self::slider_row(ui, "50 Hz interference", 0.0, 1.0, &mut self.model.powerline_noise);

            // --- Monitor -----------------------------------------------------------
            Self::section_heading(ui, "Monitor");
            ui.horizontal(|ui| {
                ui.label(RichText::new("Paper speed").size(15.0).color(TEXT_DIM));
                for speed in [25.0_f64, 50.0, 12.5] {
                    let selected = (self.model.paper_speed_mm_s - speed).abs() < 0.01;
                    if ui
                        .selectable_label(selected, format!("{speed} mm/s"))
                        .clicked()
                    {
                        self.model.paper_speed_mm_s = speed;
                    }
                }
            });
            ui.horizontal(|ui| {
                ui.label(RichText::new("Gain").size(15.0).color(TEXT_DIM));
                for gain in [5.0_f64, 10.0, 20.0] {
                    let selected = (self.model.gain_mm_per_mv - gain).abs() < 0.01;
                    if ui.selectable_label(selected, format!("{gain:.0} mm/mV")).clicked() {
                        self.model.gain_mm_per_mv = gain;
                    }
                }
            });
            ui.add_space(2.0);
            if ui.button("Reset all parameters").clicked() {
                self.reset_parameters();
            }
            ui.add_space(6.0);
            ui.label(
                RichText::new("Educational simulation only — not for clinical use.")
                    .size(15.0)
                    .color(WARN),
            );

            // --- About & credits ------------------------------------------------------
            egui::CollapsingHeader::new(RichText::new("About & credits — sources & licences").size(15.0))
                .show(ui, |ui| {
                    ui.label(RichText::new(
                        "ECG Simulator (Rust/egui port of the Godot 4 original). Synthetic rhythms are generated analytically at run time.",
                    ).size(13.0).color(TEXT_DIM));
                    ui.label(RichText::new(
                        "Real-patient examples: Wagner P, Strodthoff N, Bousseljot R, Samek W, Schaeffter T. PTB-XL, a large publicly available electrocardiography dataset. Scientific Data 7, 154 (2020). doi:10.13026/kfzx-aw45. Licensed CC BY 4.0.",
                    ).size(13.0).color(TEXT_DIM));
                    ui.label(RichText::new(
                        "PTB-XL: https://physionet.org/content/ptb-xl/1.0.3/",
                    ).size(13.0).color(CYAN));
                    ui.label(RichText::new(
                        "Port note: the waveform engine is a line-for-line port of src/ecg/ecg_synth.gd; the same behavioural test suite runs in CI for both builds.",
                    ).size(13.0).color(TEXT_FAINT));
                });
        });
    }
}

impl eframe::App for EcgApp {
    fn ui(&mut self, ui: &mut egui::Ui, _frame: &mut eframe::Frame) {
        let ctx = ui.ctx().clone();
        let dt = ctx.input(|i| i.stable_dt).clamp(0.0, 0.1) as f64;
        self.advance(dt);

        // Keyboard shortcuts.
        let mut toggle_running = false;
        let mut toggle_sound = false;
        let mut toggle_controls = false;
        let mut toggle_focus = false;
        ctx.input(|i| {
            toggle_running = i.key_pressed(egui::Key::Space);
            toggle_sound = i.key_pressed(egui::Key::P);
            toggle_controls = i.key_pressed(egui::Key::C);
            toggle_focus = i.key_pressed(egui::Key::A);
        });
        if toggle_running {
            self.running = !self.running;
        }
        if toggle_sound {
            self.sound_on = !self.sound_on;
        }
        if toggle_controls {
            self.show_controls = !self.show_controls;
        }
        if toggle_focus {
            self.focus_lead = !self.focus_lead;
        }

        egui::Panel::top("header").show(ui, |ui| self.header_ui(ui));

        egui::Panel::bottom("lead_bar").show(ui, |ui| self.lead_bar_ui(ui));

        if self.show_controls {
            egui::Panel::right("controls").show(ui, |ui| self.controls_ui(ui));
        }

        egui::CentralPanel::default().show(ui, |ui| {
                let clicked = monitor::show(
                    ui,
                    &self.model,
                    self.active_example(),
                    self.sim_time,
                    self.selected_lead,
                    self.focus_lead,
                    self.running,
                );
                if let Some(lead) = clicked {
                    self.selected_lead = lead;
                }
            });

        // The trace must animate continuously.
        ctx.request_repaint();
    }
}
