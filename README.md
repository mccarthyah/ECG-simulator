# ECG-Simulator

An interactive **12-lead ECG simulator** for education: pick a rhythm (or pathology),
watch a realistic ECG trace scroll on calibrated ECG paper, and tune the patient and
lead parameters live. Built with **Godot 4.4 (GDScript)** and exported to **HTML5**,
published with **GitHub Pages**.

> ⚕️ **Educational use only.** This is a teaching toy, not a medical device. Never use it
> for diagnosis or to guide patient care.

---

## Try it

The latest build is published automatically from `main`:

**https://mccarthyah.github.io/ECG-simulator/**

---

## What is in the prototype?

**Monitor**
* Real-time scrolling 12-lead ECG on calibrated paper (25 mm/s, 10 mm/mV), with a
  small rolling history buffer for backwards-paging.
* Sweep, roll and static viewing modes; adjustable paper speed and gain
  (including the classic "half standard" and "double standard" settings).
* Rhythm strip plus a selectable full-screen lead; leads are drawn with physiologically
  varying morphology (P-axis projection, R-wave progression, precordial T patterns).

**Rhythms**
* Normal sinus rhythm, sinus bradycardia / tachycardia / arrhythmia.
* Atrial flutter with variable block, atrial fibrillation, SVT.
* Full AV block with an underlying junctional escape rhythm.
* Pacemaker rhythm (ventricular pacing spikes, with optional atrial capture).
* Ventricular tachycardia and coarse ventricular fibrillation.
* Asystole.

**Physiology controls**
* Heart rate, 60–300 bpm.
* Axes: P-wave, QRS and T-wave electrical axes in degrees.
* Intervals: PR, QRS, QT (and therefore QTc).
* Amplitudes: P wave, QRS and T wave.
* ST-segment elevation / depression with polarity options.
* Artefacts: muscle tremor, powerline and baseline-wander noise.

**Lead personalities**
Each of the 12 leads has its own amplitude, inversion and noise profile, so the limb
leads keep Einthoven/Goldberger relationships and the precordials show a realistic
R-wave progression.

---

## Controls

| Key | Action |
| --- | --- |
| `Space` | Pause / resume |
| `1`–`9`, `0`, `-`, `=` | Select lead (I, II, …, aVF, V1 … V6, rhythm) |
| `A` | Enlarge the lead view |
| `R` | Freeze ("caliper") mode: returns the scrolling trace to the first page |
| `H` | Toggle the help overlay |
| `P` | Heartbeat audio on/off |
| `C` | Open / close the controls panel |
| `I` | About & credits — data sources and licences |

On touch screens, tap a lead button to show it large, and open the **Controls** sheet
(top-right button, or `C`) to adjust the model — it is full-screen on narrow windows
with large tap targets, and a right-hand panel on wide ones. Tap the dimmed backdrop
or the **✕ Done** button to dismiss it.

## Real patient ECGs (open licences)

The **Controls** panel (`C`) contains a "Real patient ECGs — PTB-XL" section:
twenty real 12-lead recordings (MI / STTC / CD / hypertrophy / normal, 10 s at
100 Hz) from [PTB-XL](https://physionet.org/content/ptb-xl/1.0.3/), selected by
the curation tool and shown in the monitor with paper speed, gain and layout
identical to the simulated rhythms. Pick "Simulated ECG" to go back. All of
them are **CC BY 4.0** — commercial use is explicitly allowed with attribution;
the required attribution and full provenance are shown in the app under
**About & credits** (`I`) and travel with each record in
`assets/data/ecg_examples/index.json`. The licence allowlist and the
commercial-use checklist live in
[`docs/DATA-SOURCES.md`](docs/DATA-SOURCES.md); examples are regenerated in CI
by `.github/workflows/generate-examples.yml`.

No credentialed-DUA corpora (e.g. MIMIC-IV-ECG) are ever bundled.

---

## Project layout

```
├── project.godot            # Godot 4.4 project (GL Compatibility renderer, web-friendly)
├── scenes/                  # Main scene + reusable components
├── src/
│   ├── ecg/
│   │   ├── ecg_model.gd     # State that defines the simulator (rhythm, HR, axes, intervals, amplitudes)
│   │   ├── ecg_synth.gd     # Deterministic 12-lead waveform synthesis (single source of truth)
│   │   └── rhythm_presets.gd# Rhythm & pathology presets applied to the model
│   ├── ui/                  # Monitor, control panel, custom widgets
│   └── audio/               # Heartbeat + monitor audio
├── ui/
│   ├── theme/               # Clinical dark theme (tres)
│   └── icon.svg
├── assets/fonts/            # Inter + JetBrains Mono (SIL OFL, woff for web)
├── rust/                    # Native Windows port in Rust (see docs/RUST-WINDOWS.md)
│   ├── ecg_core/            # Pure-Rust synthesiser core (mirrors src/ecg + example library)
│   └── ecg_app/             # egui/eframe desktop app with cpal lub-dub audio
└── .github/workflows/       # CI: lint/template tests → web export → GitHub Pages; rust-windows.yml builds the .exe
```

The waveform generator is deliberately **engine-agnostic pure GDScript**: no scene-tree
access, no `_process`, deterministic in time. That means it can be exercised by the same
script in the browser game and in a headless Godot test run in CI.
The same engine also exists as a **pure-Rust core** under `rust/` (a line-for-line port)
powering a native Windows build — see [docs/RUST-WINDOWS.md](docs/RUST-WINDOWS.md).

---

## Develop locally

Requirements: [Godot 4.4.x](https://godotengine.org/download) (standard build; use
4.4.1 to match CI) and optionally Chromium/Firefox for browser testing.

1. Open `project.godot` in the Godot editor and hit **F6/F5**.
2. Headless smoke + synth tests:
   ```bash
   godot --headless --path . -s res://tools/ci/run_tests.gd
   godot --headless --path . --quit-after 120   # boots main scene for 120 frames
   ```
3. Web export (after installing the 4.4.1 export templates):
   ```bash
   mkdir -p build/web
   godot --headless --path . --export-release "Web" build/web/index.html
   python3 -m http.server 8000 --directory build/web
   ```
   Open <http://localhost:8000/>.

## Deploy

GitHub Actions (`.github/workflows/deploy.yml`) does the whole thing on every push
to `main`:

1. Lint every GDScript file with `gdlint` (fail fast on syntax problems).
2. Run the headless synth self-test.
3. Install the Godot **4.4.1 web export templates** and export a no-thread,
   no-extension web build (so it works on plain GitHub Pages without
   `SharedArrayBuffer` / COOP-COEP headers).
4. Boot the exported build headlessly and assert it reaches the main scene.
5. Upload the build as a Pages artifact and deploy.

Anything built by CI is exported from the project sources with the committed
`export_presets.cfg`; no build artefacts are committed.
