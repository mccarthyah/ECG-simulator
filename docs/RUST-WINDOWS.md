# The Windows build (Rust) of the ECG simulator

A native Windows version of the [Godot](https://github.com/mccarthyah/ECG-simulator)
12‑lead ECG simulator, written in Rust with [egui](https://github.com/emilk/egui).
Everything under `rust/` is a deliberate, feature‑for‑feature mirror of the Godot
project — this document is the map between the two.

> **Status:** thought experiment. The synthesiser core is a line‑for‑line port
> and is covered by the same behavioural tests as the Godot build, but the
> native UI has only been verified to *compile* on CI hardware. Nobody has run
> it on a real desktop yet — treat the first run as a bring‑up.

## Why

The Godot app exports to the web (HTML5/GitHub Pages) from a phone/desktop
browser. This port asks: what does the same deterministic simulator look like as
an ordinary native Windows executable, with no game engine, no web tech and no
shared‑array‑buffer caveats?

## Layout

```
rust/
├── Cargo.toml                  workspace (resolver = "2")
├── ecg_core/                   the engine — pure Rust, no UI, no audio
│   ├── src/model.rs            EcgModel  ← src/ecg/ecg_model.gd
│   ├── src/synth.rs            synthesiser ← src/ecg/ecg_synth.gd
│   ├── src/presets.rs          rhythm presets ← src/ecg/rhythm_presets.gd
│   ├── src/examples.rs         PTB-XL excerpts ← src/ecg/example_library.gd
│   └── tests/synth_tests.rs    port of tools/ci/run_tests.gd
└── ecg_app/                    the native window — eframe/egui + cpal
    ├── src/main.rs             app state + UI ← src/app/sim_state.gd, src/ui/*.gd
    ├── src/monitor.rs          ECG paper view ← src/ui/ecg_monitor.gd
    └── src/audio.rs            lub-dub heart sounds ← src/audio/heart_audio.gd
```

The bundled real‑patient excerpts (`assets/data/ecg_examples/signals.bin`,
~480 KB of int16 µV) are embedded into the binary with `include_bytes!` via
`include_str!/include_bytes!` in `ecg_core/src/examples.rs`, so the executable
is fully self‑contained. The CC BY 4.0 attribution strings from the index are
carried through and shown in the About section — keep them if you redistribute.

## Feature parity with the Godot build

| Godot | Rust/Windows | Notes |
| --- | --- | --- |
| Deterministic analytic synthesiser (Gaussian waves) | ✅ line‑for‑line port | same equations, same constants, bit‑compatible inputs |
| 12‑lead overview grid + rhythm strip | ✅ custom‑painted egui view | `monitor.rs` |
| PTB‑XL 1.0.3 real patient excerpts (CC BY 4.0) | ✅ embedded, DC‑centred, grouped by superclass | attribution retained |
| Rhythm presets (NSR … asystole) | ✅ all 12 | same ids, names, grouping |
| Synthesised lub‑dub (S1/S2) on each beat | ✅ cpal output stream | no sample files; same envelope |
| Rate/axis/interval/amplitude/ST/artefact sliders | ✅ same ranges (PR #10/#11) | ventricular 20–250, atrial 40–360 with caption |
| Paper speed 12.5/25/50 mm/s, gain 5/10/20 mm/mV | ✅ | |
| QTc (Bazett) + PR in header, beat pulse dot | ✅ | |
| Control sheet | right‑hand panel toggled with `C` / ☰ button | modal sheet replaced by a persistent toggleable panel |
| Keyboard shortcuts (Space, P, C, A) | ✅ | |
| About/credits overlay | collapsing section at the bottom of the controls panel | |
| Educational use disclaimer | ✅ | "Educational simulation only — not for clinical use." |

Not ported (yet): Godot theming/`.tres` files (egui uses its own dark theme
tuned to the same palette), the HTML5 export (this is the Windows answer to
it), and save/load persistence.

## Building & running on Windows

You need a Rust toolchain (stable): https://rustup.rs

```powershell
git clone https://github.com/mccarthyah/ECG-simulator
cd ECG-simulator\rust
cargo build --release
.\target\release\ecg-sim-windows.exe
```

No system dependencies are required on Windows (cpal → WASAPI, eframe/glow →
OpenGL). On Linux, install `libasound2-dev` (cpal/ALSA) first. To cross‑compile
from Linux to Windows you would need a mingw‑w64 toolchain; the supported path
is the GitHub Actions `windows-latest` runner, which produces the `.exe` as a
workflow artifact on every change under `rust/`.

## CI

`.github/workflows/rust-windows.yml` runs on every PR/push touching `rust/`:

1. **ubuntu-latest** — `cargo test -p ecg-core` (the behavioural suite, ~40 s)
2. **windows-latest** — `cargo test --workspace` then `cargo build --release`,
   uploading `ecg-sim-windows.exe` as a build artifact.

The authoring sandbox had no Rust toolchain, so compilation was verified only
through this workflow. If you change synthesiser constants, both this suite and
the Godot `tools/ci/run_tests.gd` must stay green — they check the same
physiological behaviour (Einthoven's law, R‑wave progression, Bazett QTc,
preset rhythms, noise determinism).

## Known limitations

- The app compiles on CI; it has **not been run** on a real display. Painting,
  sizing and panel defaults are all code‑reviewed but unexercised.
- Audio opens the default output device as f32; devices restricted to other
  sample formats get silence (the app runs normally).
- The controls panel uses egui's stock dark theme with palette tweaks; it is
  not yet pixel‑matched to the Godot UI.
- Bazett QTc above ~150 bpm over‑corrects (same caveat as the Godot build).
