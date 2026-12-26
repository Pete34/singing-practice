class_name PitchDetector
extends RefCounted

## YIN pitch detector with a configurable noise gate.
## Reads stereo frames from AudioEffectCapture and reports MIDI + confidence.

var noise_gate: float = 0.012
var yin_threshold: float = 0.15
var min_hz: float = 70.0
var max_hz: float = 1000.0
var analysis_rate: float = 16000.0
var window_size: int = 1024

var current_midi: float = NAN
var current_confidence: float = 0.0
var current_hz: float = 0.0
var last_rms: float = 0.0

var _capture: AudioEffectCapture
var _mix_rate: float = 44100.0
var _ring: PackedFloat32Array = PackedFloat32Array()
var _write_index: int = 0
var _filled: int = 0
var _decimate: int = 2
var _decimate_accum: float = 0.0
var _decimate_count: int = 0


func setup(capture: AudioEffectCapture) -> void:
	_capture = capture
	_mix_rate = AudioServer.get_mix_rate()
	_decimate = maxi(1, int(round(_mix_rate / analysis_rate)))
	analysis_rate = _mix_rate / float(_decimate)
	_ring.resize(window_size)
	_ring.fill(0.0)
	_write_index = 0
	_filled = 0
	if _capture:
		_capture.clear_buffer()


func set_noise_gate(value: float) -> void:
	noise_gate = clampf(value, 0.0, 0.2)


func poll() -> void:
	if _capture == null:
		current_midi = NAN
		current_confidence = 0.0
		return

	var available := _capture.get_frames_available()
	if available <= 0:
		return

	var frames: PackedVector2Array = _capture.get_buffer(available)
	for frame in frames:
		var mono := 0.5 * (frame.x + frame.y)
		_decimate_accum += mono
		_decimate_count += 1
		if _decimate_count >= _decimate:
			_push_sample(_decimate_accum / float(_decimate_count))
			_decimate_accum = 0.0
			_decimate_count = 0

	if _filled >= window_size:
		_analyze()


func _push_sample(sample: float) -> void:
	_ring[_write_index] = sample
	_write_index = (_write_index + 1) % window_size
	_filled = mini(window_size, _filled + 1)


func _ordered_window() -> PackedFloat32Array:
	var ordered := PackedFloat32Array()
	ordered.resize(window_size)
	for i in range(window_size):
		ordered[i] = _ring[(_write_index + i) % window_size]
	return ordered


func _analyze() -> void:
	var window := _ordered_window()
	var rms := 0.0
	for sample in window:
		rms += sample * sample
	rms = sqrt(rms / float(window_size))
	last_rms = rms

	if rms < noise_gate:
		current_hz = 0.0
		current_midi = NAN
		current_confidence = 0.0
		return

	var result := _yin(window)
	current_hz = result.hz
	current_confidence = result.confidence
	if result.hz <= 0.0 or result.confidence < 0.45:
		current_midi = NAN
		return
	current_midi = 69.0 + 12.0 * log(result.hz / 440.0) / log(2.0)


func _yin(samples: PackedFloat32Array) -> Dictionary:
	var n := samples.size()
	var half := int(n / 2)
	var tau_min: int = maxi(2, int(analysis_rate / max_hz))
	var tau_max: int = mini(half - 1, int(analysis_rate / min_hz))
	if tau_max <= tau_min:
		return {"hz": 0.0, "confidence": 0.0}

	var yin := PackedFloat32Array()
	yin.resize(tau_max + 1)
	yin[0] = 1.0
	var running := 0.0

	for tau in range(1, tau_max + 1):
		var sum := 0.0
		for i in range(half):
			var delta := samples[i] - samples[i + tau]
			sum += delta * delta
		running += sum
		yin[tau] = 1.0 if running <= 0.0 else sum * float(tau) / running

	var tau_est := -1
	for tau in range(tau_min, tau_max):
		if yin[tau] < yin_threshold:
			while tau + 1 <= tau_max and yin[tau + 1] < yin[tau]:
				tau += 1
			tau_est = tau
			break

	if tau_est < 0:
		var best_tau: int = tau_min
		var best_val: float = yin[tau_min]
		for tau in range(tau_min + 1, tau_max + 1):
			if yin[tau] < best_val:
				best_val = yin[tau]
				best_tau = tau
		if best_val > 0.45:
			return {"hz": 0.0, "confidence": 0.0}
		tau_est = best_tau

	var better := float(tau_est)
	if tau_est > 1 and tau_est < tau_max:
		var s0 := yin[tau_est - 1]
		var s1 := yin[tau_est]
		var s2 := yin[tau_est + 1]
		var denom := 2.0 * (2.0 * s1 - s2 - s0)
		if absf(denom) > 0.0000001:
			better += (s2 - s0) / denom

	if better <= 0.0:
		return {"hz": 0.0, "confidence": 0.0}

	var hz := analysis_rate / better
	if hz < min_hz or hz > max_hz:
		return {"hz": 0.0, "confidence": 0.0}

	var confidence := clampf(1.0 - yin[tau_est], 0.0, 1.0)
	return {"hz": hz, "confidence": confidence}
