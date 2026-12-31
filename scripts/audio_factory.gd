class_name AudioFactory
extends RefCounted

const MIX_RATE := 48000


static func _wave_from(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = MIX_RATE
	wave.stereo = false
	wave.data = bytes
	return wave


static func footstep(variation: int = 0) -> AudioStreamWAV:
	var length := int(MIX_RATE * 0.115)
	var samples := PackedFloat32Array()
	samples.resize(length)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9127 + variation * 7919
	for i in length:
		var t := float(i) / MIX_RATE
		var envelope := exp(-t * 32.0) * smoothstep(0.0, 0.004, t)
		var thump := sin(TAU * (92.0 + variation * 7.0) * t) * 0.52
		var grit := rng.randf_range(-1.0, 1.0) * 0.34
		samples[i] = (thump + grit) * envelope
	return _wave_from(samples)


static func gunshot() -> AudioStreamWAV:
	var length := int(MIX_RATE * 0.36)
	var samples := PackedFloat32Array()
	samples.resize(length)
	var rng := RandomNumberGenerator.new()
	rng.seed = 770077
	var filtered_noise := 0.0
	for i in length:
		var t := float(i) / MIX_RATE
		var crack_env := exp(-t * 46.0)
		var tail_env := exp(-t * 10.5)
		filtered_noise = lerpf(filtered_noise, rng.randf_range(-1.0, 1.0), 0.42)
		var body := sin(TAU * (118.0 - t * 95.0) * t) * tail_env * 0.62
		var crack := filtered_noise * crack_env * 0.95
		var echo := sin(TAU * 67.0 * t) * maxf(0.0, t - 0.035) * tail_env * 0.28
		samples[i] = (body + crack + echo) * 0.82
	return _wave_from(samples)


static func reload_sound() -> AudioStreamWAV:
	var length := int(MIX_RATE * 0.55)
	var samples := PackedFloat32Array()
	samples.resize(length)
	var rng := RandomNumberGenerator.new()
	rng.seed = 88211
	for i in length:
		var t := float(i) / MIX_RATE
		var click_a := exp(-absf(t - 0.045) * 115.0)
		var click_b := exp(-absf(t - 0.31) * 95.0)
		var click_c := exp(-absf(t - 0.48) * 135.0)
		var metal := sin(TAU * 1550.0 * t) * 0.45 + rng.randf_range(-0.25, 0.25)
		samples[i] = metal * (click_a + click_b * 0.75 + click_c * 0.9) * 0.55
	return _wave_from(samples)


static func pickup() -> AudioStreamWAV:
	var length := int(MIX_RATE * 0.24)
	var samples := PackedFloat32Array()
	samples.resize(length)
	for i in length:
		var t := float(i) / MIX_RATE
		var env := sin(PI * clampf(t / 0.24, 0.0, 1.0))
		var sweep := sin(TAU * (520.0 + 820.0 * t) * t)
		samples[i] = sweep * env * 0.34
	return _wave_from(samples)


static func empty_click() -> AudioStreamWAV:
	var length := int(MIX_RATE * 0.07)
	var samples := PackedFloat32Array()
	samples.resize(length)
	for i in length:
		var t := float(i) / MIX_RATE
		samples[i] = sin(TAU * 940.0 * t) * exp(-t * 70.0) * 0.38
	return _wave_from(samples)


static func melee_swing() -> AudioStreamWAV:
	var length := int(MIX_RATE * 0.19)
	var samples := PackedFloat32Array()
	samples.resize(length)
	for i in length:
		var t := float(i) / MIX_RATE
		var envelope := sin(PI * clampf(t / 0.19, 0.0, 1.0)) * exp(-t * 4.0)
		var sweep := sin(TAU * (1250.0 - t * 4800.0) * t)
		var air := sin(float(i) * 1.618) * 0.24
		samples[i] = (sweep * 0.38 + air) * envelope
	return _wave_from(samples)


static func background_music() -> AudioStreamWAV:
	# Eight-second, seamless chiptune loop at 120 BPM. Every voice is synthesized locally.
	var duration := 8.0
	var length := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(length)
	var melody := [76, 79, 83, 79, 74, 78, 81, 78, 71, 74, 78, 74, 69, 73, 76, 73,
		76, 79, 83, 86, 81, 78, 74, 78, 71, 74, 78, 81, 76, 73, 69, 73]
	var bass := [40, 40, 43, 43, 38, 38, 45, 45]
	for i in length:
		var t := float(i) / MIX_RATE
		var step := int(t / 0.25) % melody.size()
		var local_step := fmod(t, 0.25)
		var note_envelope := clampf((0.25 - local_step) * 8.0, 0.0, 1.0)
		var melody_frequency := 440.0 * pow(2.0, (float(melody[step]) - 69.0) / 12.0)
		var melody_voice := (1.0 if sin(TAU * melody_frequency * local_step) >= 0.0 else -1.0) * note_envelope
		var bass_step := int(t) % bass.size()
		var bass_local := fmod(t, 1.0)
		var bass_frequency := 440.0 * pow(2.0, (float(bass[bass_step]) - 69.0) / 12.0)
		var bass_voice := (1.0 if fmod(bass_frequency * bass_local, 1.0) < 0.5 else -1.0) * (1.0 - bass_local * 0.42)
		var beat_local := fmod(t, 0.5)
		var kick := sin(TAU * (78.0 - beat_local * 70.0) * beat_local) * exp(-beat_local * 18.0)
		var hat_gate := 1.0 if fmod(t, 0.25) < 0.035 else 0.0
		var noise := sin(float(i * 73 + 19)) * hat_gate * 0.18
		var mixed := melody_voice * 0.34 + bass_voice * 0.22 + kick * 0.28 + noise
		# Coarse quantization is deliberate: it gives the loop its 8-bit character.
		samples[i] = roundf(clampf(mixed, -1.0, 1.0) * 18.0) / 18.0
	var wave := _wave_from(samples)
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wave.loop_begin = 0
	wave.loop_end = length
	return wave
