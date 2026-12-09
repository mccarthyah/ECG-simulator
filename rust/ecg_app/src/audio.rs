//! Synthesised heart sounds — a low "lub-dub" played on every detected beat.
//! Port of src/audio/heart_audio.gd using cpal (no sample files).

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use std::f64::consts::TAU;
use std::sync::{Arc, Mutex};

const THUMP_LENGTH: f64 = 0.11;
const SECOND_GAP: f64 = 0.30;

struct Voice {
    /// Seconds since stream start at which this thump sounds.
    onset: f64,
    amp: f64,
}

struct Shared {
    /// Seconds since the stream started.
    clock: f64,
    voices: Vec<Voice>,
}

/// Handle to the output stream. Dropping it silences audio.
pub struct HeartAudio {
    stream: cpal::Stream,
    shared: Arc<Mutex<Shared>>,
}

impl HeartAudio {
    /// Open the default output device and start a (initially silent) stream.
    /// Returns None when no suitable output is available — the app runs fine
    /// without sound then.
    pub fn new() -> Option<Self> {
        let host = cpal::default_host();
        let device = host.default_output_device()?;
        let supported = device.default_output_config().ok()?;
        if supported.sample_format() != cpal::SampleFormat::F32 {
            // Keep the port simple: only f32 output devices. CI has no audio
            // hardware anyway; this only affects exotic endpoints.
            return None;
        }
        let config = supported.config();
        let sample_rate = config.sample_rate as f64;
        let channels = config.channels as usize;
        let shared = Arc::new(Mutex::new(Shared {
            clock: 0.0,
            voices: Vec::new(),
        }));
        let shared_in_cb = Arc::clone(&shared);
        let stream = device
            .build_output_stream(
                config,
                move |data: &mut [f32], _: &cpal::OutputCallbackInfo| {
                    let mut state = match shared_in_cb.lock() {
                        Ok(s) => s,
                        Err(poisoned) => poisoned.into_inner(),
                    };
                    let frame_count = data.len() / channels.max(1);
                    for frame in 0..frame_count {
                        let t = state.clock;
                        let mut sample = 0.0f64;
                        for voice in &state.voices {
                            let vt = t - voice.onset;
                            if vt < 0.0 || vt >= THUMP_LENGTH {
                                continue;
                            }
                            let env = (-vt * 34.0).exp() * (1.0 - (-vt * 300.0).exp());
                            let body = (TAU * 58.0 * vt).sin() * 0.8
                                + (TAU * 124.0 * vt).sin() * 0.25;
                            let click = (TAU * 900.0 * vt).sin() * (-vt * 220.0).exp() * 0.12;
                            sample += (body + click) * env * voice.amp;
                        }
                        let out = sample.clamp(-1.0, 1.0) as f32;
                        for ch in 0..channels.max(1) {
                            data[frame * channels + ch] = out;
                        }
                        state.clock += 1.0 / sample_rate;
                    }
                    // Drop fully-played-out voices.
                    let now = state.clock;
                    state.voices.retain(|v| now - v.onset < THUMP_LENGTH + 0.05);
                },
                |err| {
                    eprintln!("ecg-sim: audio stream error: {err}");
                },
                None,
            )
            .ok()?;
        stream.play().ok()?;
        Some(HeartAudio { stream, shared })
    }

    /// Fire the S1 ("lub") and S2 ("dub") pair at the moment a beat is noted.
    pub fn lub_dub(&self) {
        if let Ok(mut state) = self.shared.lock() {
            let t = state.clock;
            state.voices.push(Voice { onset: t, amp: 1.0 });
            state.voices.push(Voice {
                onset: t + SECOND_GAP,
                amp: 0.62,
            });
        }
    }
}

impl Drop for HeartAudio {
    fn drop(&mut self) {
        // Keep the type honest: silencing is enough, cpal stops on drop.
        let _ = &self.stream;
    }
}
