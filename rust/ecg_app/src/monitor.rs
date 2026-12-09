//! Immediate-mode ECG paper: 12-lead overview grid plus a scrolling rhythm
//! strip. Port of src/ui/ecg_monitor.gd.

use ecg_core::{build_timeline, sample_voltage, EcgModel, ExampleRecord, Rhythm, LEAD_NAMES};
use egui::{Color32, FontId, Pos2, Rect, Stroke, Vec2};

const PX_PER_MM: f32 = 4.0;
const GRID_COLS: usize = 4;
const GRID_ROWS: usize = 3;
const GRID_GAP: f32 = 8.0;
const STRIP_HEIGHT_FRACTION: f32 = 0.34;
const MARGIN: f32 = 12.0;

const MONITOR_BG: Color32 = Color32::from_rgb(7, 12, 18);
const CELL_BG: Color32 = Color32::from_rgba_premultiplied(0, 0, 0, 77);
const STRIP_BG: Color32 = Color32::from_rgba_premultiplied(3, 5, 8, 235);
const MINOR: Color32 = Color32::from_rgba_premultiplied(96, 131, 173, 18);
const MAJOR: Color32 = Color32::from_rgba_premultiplied(96, 131, 173, 43);
const TEXT_DIM: Color32 = Color32::from_rgb(163, 177, 198);
const TEXT_FAINT: Color32 = Color32::from_rgb(107, 125, 151);
const ACCENT: Color32 = Color32::from_rgb(61, 220, 151);
const CYAN: Color32 = Color32::from_rgb(125, 211, 252);
const DANGER: Color32 = Color32::from_rgb(248, 113, 113);
const BORDER: Color32 = Color32::from_rgb(30, 43, 61);
const BORDER2: Color32 = Color32::from_rgb(44, 62, 87);

/// Linear-interpolated sample of a bundled real recording at time `t`
/// (wraps through the 10 s excerpt seamlessly).
fn sample_example(record: &ExampleRecord, lead: usize, t: f64) -> f64 {
    let n = record.samples_per_lead;
    let t_local = t.rem_euclid(record.duration_s());
    let pos = t_local * record.sampling_rate as f64;
    let base_index = pos.floor();
    let i0 = (base_index as usize) % n;
    let i1 = (i0 + 1) % n;
    let frac = pos - base_index;
    let samples = &record.leads[lead];
    samples[i0] + (samples[i1] - samples[i0]) * frac
}

fn grid_rect(area: Rect) -> Rect {
    let h = ((area.height() - 24.0) * (1.0 - STRIP_HEIGHT_FRACTION) - GRID_GAP - 12.0).max(100.0);
    Rect::from_min_size(
        area.min + Vec2::new(MARGIN, MARGIN),
        Vec2::new(area.width() - 2.0 * MARGIN, h),
    )
}

fn strip_rect(area: Rect) -> Rect {
    let grid = grid_rect(area);
    let y = grid.max.y + GRID_GAP;
    Rect::from_min_max(
        Pos2::new(area.min.x + MARGIN, y),
        Pos2::new(area.max.x - MARGIN, area.max.y - MARGIN),
    )
}

fn lead_cell_rect(grid: Rect, index: usize) -> Rect {
    let cell_w = (grid.width() - GRID_GAP * (GRID_COLS as f32 - 1.0)) / GRID_COLS as f32;
    let cell_h = (grid.height() - GRID_GAP * (GRID_ROWS as f32 - 1.0)) / GRID_ROWS as f32;
    let row = index / GRID_COLS;
    let col = index % GRID_COLS;
    Rect::from_min_size(
        grid.min + Vec2::new(col as f32 * (cell_w + GRID_GAP), row as f32 * (cell_h + GRID_GAP)),
        Vec2::new(cell_w, cell_h),
    )
}

fn draw_grid_paper(painter: &egui::Painter, rect: Rect) {
    // Minor lines every 1 mm, major lines every 5 mm.
    let mut x = rect.min.x;
    let mut i = 0usize;
    while x <= rect.max.x {
        let major = i % 5 == 0;
        painter.line_segment(
            [Pos2::new(x, rect.min.y), Pos2::new(x, rect.max.y)],
            Stroke::new(1.0, if major { MAJOR } else { MINOR }),
        );
        x += PX_PER_MM;
        i += 1;
    }
    let mut y = rect.min.y;
    let mut j = 0usize;
    while y <= rect.max.y {
        let major = j % 5 == 0;
        painter.line_segment(
            [Pos2::new(rect.min.x, y), Pos2::new(rect.max.x, y)],
            Stroke::new(1.0, if major { MAJOR } else { MINOR }),
        );
        y += PX_PER_MM;
        j += 1;
    }
}

/// Sample `lead` across `area`, with "now" at the right edge.
#[allow(clippy::too_many_arguments)]
fn draw_lead_wave(
    painter: &egui::Painter,
    area: Rect,
    model: &EcgModel,
    example: Option<&ExampleRecord>,
    sim_time: f64,
    lead: usize,
    width: f32,
    alpha: f32,
    running: bool,
) {
    let paper_speed = model.paper_speed_mm_s.max(1.0);
    let gain = model.gain_mm_per_mv.max(0.1);
    let duration = area.width() as f64 / PX_PER_MM as f64 / paper_speed;
    let t_now = sim_time;
    let t_start = t_now - duration;
    let peaks = if example.is_some() {
        Vec::new()
    } else {
        build_timeline(model, t_now, 0.0, duration + 0.6, 0.0)
    };
    let baseline = area.min.y + area.height() * 0.60;
    let color = Color32::from_rgba_unmultiplied(61, 224, 151, (alpha * 255.0) as u8);
    let mut points: Vec<Pos2> = Vec::with_capacity(area.width() as usize + 1);
    let mut x = 0.0f32;
    while x <= area.width() {
        let t = t_start + x as f64 / PX_PER_MM as f64 / paper_speed;
        let mv = match example {
            Some(record) => sample_example(record, lead, t),
            None => sample_voltage(model, lead, t, &peaks),
        };
        points.push(Pos2::new(
            area.min.x + x,
            baseline - (mv * gain * PX_PER_MM as f64) as f32,
        ));
        x += 1.0;
    }
    if points.len() >= 2 {
        painter.line(points, Stroke::new(width, color));
    }
    if !running && alpha >= 1.0 {
        painter.rect_filled(area, 0.0, Color32::from_black_alpha(31));
    }
}

/// 1 mV calibration pulse in the bottom-right of the strip.
fn draw_calibration(painter: &egui::Painter, area: Rect, gain_mm_per_mv: f64) {
    let w = 22.0f32;
    let mut h = (gain_mm_per_mv * PX_PER_MM as f64) as f32;
    h = h.clamp(12.0, area.height() * 0.7);
    let x0 = area.max.x - w - 12.0;
    let y0 = area.max.y - 14.0;
    let pts = vec![
        Pos2::new(x0, y0),
        Pos2::new(x0, y0 - h),
        Pos2::new(x0 + w * 0.35, y0 - h),
        Pos2::new(x0 + w * 0.35, y0),
        Pos2::new(x0 + w * 0.65, y0),
        Pos2::new(x0 + w * 0.65, y0 - h),
        Pos2::new(x0 + w, y0 - h),
        Pos2::new(x0 + w, y0),
    ];
    painter.line(pts, Stroke::new(1.3, Color32::from_rgba_unmultiplied(140, 191, 255, 115)));
    painter.text(
        Pos2::new(x0, y0 - h - 6.0),
        egui::Align2::LEFT_BOTTOM,
        "1 mV",
        FontId::monospace(14.0),
        TEXT_FAINT,
    );
}

#[allow(clippy::too_many_arguments)]
pub fn show(
    ui: &mut egui::Ui,
    model: &EcgModel,
    example: Option<&ExampleRecord>,
    sim_time: f64,
    selected_lead: usize,
    focus_lead: bool,
    running: bool,
) -> Option<usize> {
    let area = ui.available_rect_before_wrap();
    let response = ui.allocate_rect(area, egui::Sense::click());
    let painter = ui.painter_at(area);
    painter.rect_filled(area, 0.0, MONITOR_BG);
    draw_grid_paper(&painter, area);

    if focus_lead {
        let strip = Rect::from_min_max(
            area.min + Vec2::new(MARGIN, MARGIN),
            area.max - Vec2::new(MARGIN, MARGIN),
        );
        draw_strip(&painter, strip, model, example, sim_time, selected_lead, running);
        return None;
    }

    let grid = grid_rect(area);
    painter.rect_filled(grid, 0.0, Color32::from_rgba_premultiplied(4, 6, 9, 140));
    for i in 0..12usize {
        let cell = lead_cell_rect(grid, i);
        painter.rect_filled(cell, 0.0, CELL_BG);
        if i == selected_lead {
            painter.rect_stroke(cell, 0.0, Stroke::new(1.5, ACCENT), egui::StrokeKind::Inside);
        }
        draw_lead_wave(&painter, cell, model, example, sim_time, i, 1.3, 0.55, running);
        let label_color = if i == selected_lead { ACCENT } else { TEXT_DIM };
        painter.text(
            cell.min + Vec2::new(7.0, 5.0),
            egui::Align2::LEFT_TOP,
            LEAD_NAMES[i],
            FontId::proportional(19.0),
            label_color,
        );
    }
    painter.rect_stroke(grid, 0.0, Stroke::new(1.0, BORDER), egui::StrokeKind::Inside);

    let strip = strip_rect(area);
    draw_strip(&painter, strip, model, example, sim_time, selected_lead, running);

    // Hit test for overview cells.
    if response.clicked() {
        if let Some(pos) = response.hover_pos() {
            for i in 0..12usize {
                if lead_cell_rect(grid, i).contains(pos) {
                    return Some(i);
                }
            }
        }
    }
    None
}

#[allow(clippy::too_many_arguments)]
fn draw_strip(
    painter: &egui::Painter,
    area: Rect,
    model: &EcgModel,
    example: Option<&ExampleRecord>,
    sim_time: f64,
    selected_lead: usize,
    running: bool,
) {
    painter.rect_filled(area, 0.0, STRIP_BG);
    painter.rect_stroke(area, 0.0, Stroke::new(1.0, BORDER2), egui::StrokeKind::Inside);
    draw_lead_wave(painter, area, model, example, sim_time, selected_lead, 2.0, 1.0, running);
    painter.text(
        area.min + Vec2::new(10.0, 6.0),
        egui::Align2::LEFT_TOP,
        LEAD_NAMES[selected_lead],
        FontId::proportional(24.0),
        ACCENT,
    );
    if let Some(record) = example {
        let credit = format!("REAL PATIENT — PTB-XL #{} · CC BY 4.0", record.record_id);
        painter.text(
            area.max - Vec2::new(10.0, area.height() - 8.0),
            egui::Align2::RIGHT_TOP,
            credit,
            FontId::monospace(13.0),
            CYAN,
        );
    } else if model.rhythm == Rhythm::VentricularFib || model.rhythm == Rhythm::Asystole {
        painter.text(
            area.max - Vec2::new(10.0, area.height() - 6.0),
            egui::Align2::RIGHT_TOP,
            "CHECK PULSE",
            FontId::proportional(20.0),
            DANGER,
        );
    }
    let info = format!(
        "{:.0} mm/s   {:.0} mm/mV",
        model.paper_speed_mm_s, model.gain_mm_per_mv
    );
    painter.text(
        area.max - Vec2::new(10.0, 10.0),
        egui::Align2::RIGHT_BOTTOM,
        info,
        FontId::monospace(15.0),
        TEXT_FAINT,
    );
    draw_calibration(painter, area, model.gain_mm_per_mv);
}
