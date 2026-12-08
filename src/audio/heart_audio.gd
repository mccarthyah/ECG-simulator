class_name HeartAudio
extends AudioStreamPlayer
## Synthesised heart sounds: a low "lub-dub" thump fired on each beat.
##
## No sample files are loaded. Tones are generated analytically into an
## [AudioStreamGeneratorPlayback] buffer every frame, which keeps the web export
## tiny and automatically follows the heart rate. The generator API is used in
## the single-threaded way recommended for web exports (push from `_process`,
## small buffer, non-blocking fills).

const SAMPLE_RATE := 22050.0
const THUMP_LENGTH := 0.11
const SECOND_GAP := 0.30

var sim: SimState

var _playback: AudioStreamGeneratorPlayback
var _voices: Array[Dictionary] = []
var _last_sim_time := 0.0
var _last_beat := -INF


func _ready() -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = SAMPLE_RATE
	generator.buffer_length = 0.12
	stream = generator
	volume_db = -10.0
	play()
	_playback = get_stream_playback()


func _process(_delta: float) -> void:
	if sim == null or _playback == null:
		return
	if sim.sim_time < _last_sim_time:
		_voices.clear()
		_last_beat = -INF
	_last_sim_time = sim.sim_time
	_detect_beats()
	var frames := _playback.get_frames_available()
	if frames > 0:
		_playback.push_buffer(_render(frames))


func _detect_beats() -> void:
	if not sim.running or not sim.sound_on:
		return
	if sim.example_active():
		# The synthetic model's rhythm does not describe a real recording.
		return
	var model := sim.model
	if not model.has_ventricular_beats():
		return
	var peaks := EcgSynth.build_timeline(model, sim.sim_time, 0.05, 0.25)
	var last := EcgSynth.last_beat(peaks, sim.sim_time)
	if last > _last_beat and sim.sim_time - last < 0.05:
		_last_beat = last
		_add_voice(0.0, 1.0)
		_add_voice(SECOND_GAP, 0.62)


func _add_voice(delay: float, amplitude: float) -> void:
	_voices.append({"delay": delay, "amp": amplitude})


## Mix all active thumps into `frames` samples. A thump is a decaying 55 Hz
## sine (the audible body of S1/S2) with a short noise burst for the "chuff".
## Each voice tracks its own start time relative to the buffer being filled, so
## a thump that begins mid-buffer is rendered correctly and voices are dropped
## once their sound has fully played out.
func _render(frames: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(frames)
	var consumed := float(frames) / SAMPLE_RATE
	var active: Array[Dictionary] = []
	for voice in _voices:
		var delay: float = voice["delay"]  # seconds until the thump starts (goes negative as it plays)
		var amp: float = voice["amp"]
		for i in frames:
			var t := float(i) / SAMPLE_RATE - delay
			if t < 0.0 or t >= THUMP_LENGTH:
				continue
			var env := exp(-t * 34.0) * (1.0 - exp(-t * 300.0))
			var body := sin(TAU * 58.0 * t) * 0.8 + sin(TAU * 124.0 * t) * 0.25
			var click := sin(TAU * 900.0 * t) * exp(-t * 220.0) * 0.12
			out[i] += Vector2.ONE * (body + click) * env * amp
		voice["delay"] = delay - consumed
		# Keep the voice only while it has not fully played out.
		if float(voice["delay"]) > -THUMP_LENGTH:
			active.append(voice)
	_voices = active
	return out
