extends Node
## Procedural audio: synthesized engine + wind/tyre noise generators, generated WAV
## one-shot effects, a generated menu music loop, and haptic pulses.
## No external audio files are used (royalty free by construction).

const MIX_RATE: float = 22050.0

var music_volume: float = 0.6
var sfx_volume: float = 0.85
var haptics: bool = true
var _menu_mode: bool = true
var _race_active: bool = false

# Race targets (set every frame by the race scene)
var t_rpm: float = 0.0
var t_load: float = 0.0
var t_speed_frac: float = 0.0
var t_squeal: float = 0.0
var t_kerb: float = 0.0
var t_tunnel: float = 0.0
var t_duck: float = 0.0

var _engine_player: AudioStreamPlayer
var _engine_pb: AudioStreamGeneratorPlayback
var _noise_player: AudioStreamPlayer
var _noise_pb: AudioStreamGeneratorPlayback
var _music_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_streams: Dictionary = {}
var _sfx_next: int = 0

var _eng_phase: float = 0.0
var _eng_sub: float = 0.0
var _eng_gain: float = 0.0
var _load_s: float = 0.0
var _noise_state: int = 22222
var _lp: float = 0.0
var _squeal_phase: float = 0.0
var _squeal_prev: float = 0.0
var _t: float = 0.0
var _music_vol_now: float = 0.0
var _haptic_cooldown: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_generators()
	_build_sfx()
	_music_player = AudioStreamPlayer.new()
	_music_player.stream = _make_music()
	_music_player.volume_db = -80.0
	add_child(_music_player)
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)


func apply_settings(settings: Dictionary) -> void:
	music_volume = clampf(float(settings.get("music_volume", 0.6)), 0.0, 1.0)
	sfx_volume = clampf(float(settings.get("sfx_volume", 0.85)), 0.0, 1.0)
	haptics = bool(settings.get("haptics", true))
	if _engine_player != null:
		_engine_player.volume_db = linear_to_db(maxf(0.0001, sfx_volume))
	if _noise_player != null:
		_noise_player.volume_db = linear_to_db(maxf(0.0001, sfx_volume))


func _setup_generators() -> void:
	_engine_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.12
	_engine_player.stream = gen
	_engine_player.volume_db = linear_to_db(maxf(0.0001, sfx_volume))
	add_child(_engine_player)
	_engine_player.play()
	_engine_pb = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_noise_player = AudioStreamPlayer.new()
	var gen2 := AudioStreamGenerator.new()
	gen2.mix_rate = MIX_RATE
	gen2.buffer_length = 0.12
	_noise_player.stream = gen2
	_noise_player.volume_db = linear_to_db(maxf(0.0001, sfx_volume))
	add_child(_noise_player)
	_noise_player.play()
	_noise_pb = _noise_player.get_stream_playback() as AudioStreamGeneratorPlayback


func set_menu_mode(menu: bool) -> void:
	_menu_mode = menu
	if not menu:
		_race_active = false
		t_rpm = 0.0
		t_load = 0.0
		t_speed_frac = 0.0
		t_squeal = 0.0
		t_kerb = 0.0
		t_tunnel = 0.0
	if _music_player != null and _music_player.stream != null and not _music_player.playing:
		_music_player.play()


func set_race_active(active: bool) -> void:
	_race_active = active
	if not active:
		t_rpm = 0.0
		t_load = 0.0
		t_speed_frac = 0.0
		t_squeal = 0.0
		t_kerb = 0.0
		t_tunnel = 0.0


func set_race_audio(rpm: float, load: float, speed_frac: float, squeal: float, kerb: float, tunnel: float) -> void:
	t_rpm = rpm
	t_load = clampf(load, 0.0, 1.0)
	t_speed_frac = clampf(speed_frac, 0.0, 1.0)
	t_squeal = clampf(squeal, 0.0, 1.0)
	t_kerb = clampf(kerb, 0.0, 1.0)
	t_tunnel = clampf(tunnel, 0.0, 1.0)
	t_duck = t_speed_frac


func pulse(ms: int = 18) -> void:
	if not haptics or _haptic_cooldown > 0.0:
		return
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)
		_haptic_cooldown = 0.05


func sfx(sfx_name: String, pitch: float = 1.0) -> void:
	if not _sfx_streams.has(sfx_name) or _sfx_players.is_empty():
		return
	var p: AudioStreamPlayer = _sfx_players[_sfx_next]
	_sfx_next = (_sfx_next + 1) % _sfx_players.size()
	p.stream = _sfx_streams[sfx_name]
	p.pitch_scale = pitch
	p.volume_db = linear_to_db(maxf(0.0001, sfx_volume)) - 2.0
	p.play()


func _process(delta: float) -> void:
	_t += delta
	_haptic_cooldown = maxf(0.0, _haptic_cooldown - delta)
	# Mix engine.
	_eng_gain = lerpf(_eng_gain, 1.0 if _race_active else 0.0, clampf(delta * 6.0, 0.0, 1.0))
	_load_s = lerpf(_load_s, t_load, clampf(delta * 10.0, 0.0, 1.0))
	if _engine_pb != null:
		var frames: int = mini(_engine_pb.get_frames_available(), 900)
		if frames > 0:
			var buf := PackedVector2Array()
			buf.resize(frames)
			for i in frames:
				buf[i] = Vector2(_gen_engine(), _gen_engine())
			_engine_pb.push_buffer(buf)
	if _noise_pb != null:
		var frames2: int = mini(_noise_pb.get_frames_available(), 900)
		if frames2 > 0:
			var buf2 := PackedVector2Array()
			buf2.resize(frames2)
			for i in frames2:
				var v: float = _gen_noise(delta * float(frames2) / maxf(MIX_RATE, 1.0) / 1.0)
				buf2[i] = Vector2(v, v)
			_noise_pb.push_buffer(buf2)
	# Music volume: calm in menus, ducked at high speed.
	if _music_player != null:
		var target: float = music_volume * (0.75 if _menu_mode else 0.22 * (1.0 - 0.75 * t_duck))
		_music_vol_now = lerpf(_music_vol_now, target, clampf(delta * 4.0, 0.0, 1.0))
		_music_player.volume_db = linear_to_db(maxf(0.00001, _music_vol_now)) - 6.0


func _next_white() -> float:
	_noise_state = int((_noise_state * 1103515245 + 12345) & 0x7fffffff)
	return float(_noise_state % 65536) / 32768.0 - 1.0


func _gen_engine() -> float:
	if _eng_gain < 0.002:
		_eng_phase = 0.0
		return 0.0
	var f: float = 38.0 + t_rpm * 0.0165
	_eng_phase += f / MIX_RATE
	if _eng_phase >= 1.0:
		_eng_phase -= 1.0
	var saw: float = _eng_phase * 2.0 - 1.0
	var pulse_w: float = 0.5 - _load_s * 0.3
	var pulse: float = 1.0 if fposmod(_eng_phase * 2.0, 1.0) > pulse_w else -1.0
	_eng_sub += f * 0.5 / MIX_RATE
	if _eng_sub >= 1.0:
		_eng_sub -= 1.0
	var sub: float = sin(_eng_sub * TAU)
	var s: float = (saw * 0.32 + pulse * 0.2 * _load_s + sub * 0.3) * (0.4 + 0.6 * _load_s)
	return clampf(s * _eng_gain * 0.5, -1.0, 1.0)


func _gen_noise(_dt: float) -> float:
	var white: float = _next_white()
	_lp = lerpf(_lp, white, 0.06)
	var wind: float = t_speed_frac * t_speed_frac * 0.42
	var sq: float = 0.0
	if t_squeal > 0.01:
		_squeal_phase += (780.0 + 180.0 * sin(_t * 23.0)) / MIX_RATE
		if _squeal_phase >= 1.0:
			_squeal_phase -= 1.0
		var raw: float = sin(_squeal_phase * TAU) * 0.5 + sin(_squeal_phase * TAU * 2.02) * 0.25
		_squeal_prev = lerpf(_squeal_prev, raw, 0.5)
		sq = (_squeal_prev + white * 0.15) * t_squeal
	var rumble: float = _lp * 5.0 * (wind * 0.5 + t_kerb * 0.9)
	var tunnel: float = white * 0.12 * t_tunnel + _lp * 0.8 * t_tunnel
	var s: float = (white * 0.22 * wind + sq * 0.42 + rumble * 0.4 + tunnel) * (1.0 if _race_active or _eng_gain > 0.01 else 0.0)
	return clampf(s, -1.0, 1.0)


# ------------------------------------------------------------------ generated WAV files
func _make_wav_from(samples: PackedFloat32Array, rate: float, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var v: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(rate)
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


func _build_sfx() -> void:
	_sfx_streams["click"] = _synth_tone(0.05, 880.0, 1200.0, "square", 0.35)
	_sfx_streams["beep"] = _synth_tone(0.17, 660.0, 660.0, "sine", 0.55)
	_sfx_streams["go"] = _synth_tone(0.45, 1320.0, 1320.0, "sine", 0.6)
	_sfx_streams["penalty"] = _synth_two_tone(0.62, 740.0, 370.0, "square", 0.42)
	_sfx_streams["lap"] = _synth_three_notes([784.0, 988.0, 1319.0], 0.09, 0.42)
	_sfx_streams["chime"] = _synth_three_notes([659.0, 880.0, 1175.0], 0.13, 0.45)
	_sfx_streams["fanfare"] = _synth_three_notes([523.0, 659.0, 784.0], 0.18, 0.5)
	_sfx_streams["thud"] = _synth_thud(0.32, 0.8)
	_sfx_streams["pit"] = _synth_pit_gun(0.55, 0.5)
	_sfx_streams["whoosh"] = _synth_thud(0.22, 0.35)


func _synth_tone(dur: float, f0: float, f1: float, shape: String, amp: float) -> AudioStreamWAV:
	var rate: float = 16000.0
	var n: int = int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	for i in n:
		var k: float = float(i) / float(n)
		var f: float = lerpf(f0, f1, k)
		phase += f / rate
		var ph: float = fposmod(phase, 1.0)
		var s: float = 0.0
		if shape == "square":
			s = 1.0 if ph < 0.5 else -1.0
		elif shape == "tri":
			s = 4.0 * absf(ph - 0.5) - 1.0
		else:
			s = sin(ph * TAU)
		var env: float = minf(1.0, k * 30.0) * (1.0 - smoothstep(0.55, 1.0, k))
		out[i] = s * env * amp
	return _make_wav_from(out, rate)


func _synth_two_tone(dur: float, f0: float, f1: float, shape: String, amp: float) -> AudioStreamWAV:
	var rate: float = 16000.0
	var n: int = int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	for i in n:
		var k: float = float(i) / float(n)
		var f: float = f0 if k < 0.45 else f1
		phase += f / rate
		var ph: float = fposmod(phase, 1.0)
		var s: float = (1.0 if ph < 0.5 else -1.0) if shape == "square" else sin(ph * TAU)
		var env: float = minf(1.0, k * 40.0) * (1.0 - smoothstep(0.75, 1.0, k))
		out[i] = s * env * amp * 0.9
	return _make_wav_from(out, rate)


func _synth_three_notes(freqs: Array, note_dur: float, amp: float) -> AudioStreamWAV:
	var rate: float = 16000.0
	var total: float = note_dur * float(freqs.size()) + 0.18
	var n: int = int(total * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	for ni in freqs.size():
		var f: float = float(freqs[ni])
		var start: int = int(float(ni) * note_dur * rate)
		var len_n: int = int((note_dur + 0.16) * rate)
		for j in len_n:
			var idx: int = start + j
			if idx >= n:
				break
			var k: float = float(j) / float(len_n)
			var env: float = minf(1.0, k * 20.0) * (1.0 - smoothstep(0.4, 1.0, k))
			var ph: float = float(j) * f / rate
			var tri: float = 4.0 * absf(fposmod(ph, 1.0) - 0.5) - 1.0
			out[idx] += (tri * 0.6 + sin(ph * TAU) * 0.4) * env * amp
	return _make_wav_from(out, rate)


func _synth_thud(dur: float, amp: float) -> AudioStreamWAV:
	var rate: float = 16000.0
	var n: int = int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	var lp: float = 0.0
	for i in n:
		var k: float = float(i) / float(n)
		var f: float = lerpf(150.0, 48.0, sqrt(k))
		phase += f / rate
		var white: float = _next_white()
		lp = lerpf(lp, white, 0.25)
		var env: float = (1.0 - k) * (1.0 - k)
		out[i] = (sin(fposmod(phase, 1.0) * TAU) * 0.75 + lp * 0.5) * env * amp
	return _make_wav_from(out, rate)


func _synth_pit_gun(dur: float, amp: float) -> AudioStreamWAV:
	var rate: float = 16000.0
	var n: int = int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var tt: float = float(i) / rate
		var k: float = float(i) / float(n)
		var click: float = fposmod(tt * 26.0, 1.0)
		var burst: float = (1.0 - smoothstep(0.05, 0.35, click)) * _next_white()
		var hum: float = sin(tt * 95.0 * TAU) * 0.25
		out[i] = (burst * 0.55 + hum) * amp * (1.0 - smoothstep(0.8, 1.0, k))
	return _make_wav_from(out, rate)


func _make_music() -> AudioStreamWAV:
	# A light 4-bar cartoon loop: bouncy bass, soft chords and a simple melody.
	var rate: float = 16000.0
	var bpm: float = 116.0
	var beat: float = 60.0 / bpm
	var bars: int = 4
	var total_beats: float = beat * 4.0 * float(bars)
	var n: int = int(total_beats * rate) + 1
	var out := PackedFloat32Array()
	out.resize(n)
	# Chords as MIDI notes (C, Am, F, G) and a simple melody.
	var chords: Array = [[60, 64, 67], [57, 60, 64], [53, 57, 60], [55, 59, 62]]
	var bass_roots: Array = [48, 45, 41, 43]
	var melody_steps: Array = [72, 76, 79, 76, 72, 74, 76, 0, 69, 72, 76, 72, 69, 71, 72, 0]
	var step_beats: float = 0.5
	for i in n:
		var tt: float = float(i) / rate
		var beat_pos: float = tt / beat
		var bar: int = int(beat_pos / 4.0) % bars
		var in_bar: float = fposmod(beat_pos, 4.0)
		var s: float = 0.0
		# Bass: eighth notes on root with octave bounce.
		var b_step: int = int(floor(in_bar / 0.5))
		var b_note: int = int(bass_roots[bar]) + (12 if (b_step % 4) == 2 else 0) - 12 * (1 if b_step == 7 else 0)
		var bf: float = 440.0 * pow(2.0, (float(b_note) - 69.0) / 12.0)
		var b_env: float = pow(1.0 - fposmod(in_bar, 0.5) / 0.5, 1.6)
		s += (sin(TAU * bf * tt) * 0.42 + (1.0 if fposmod(bf * tt, 1.0) < 0.5 else -1.0) * 0.07) * b_env * 0.5
		# Chord stabs on off-beats (soft triangle).
		var c_env: float = pow(maxf(0.0, 1.0 - fposmod(in_bar, 1.0)), 2.2)
		for note in chords[bar]:
			var cf: float = 440.0 * pow(2.0, (float(note) - 69.0) / 12.0)
			s += sin(TAU * cf * tt) * 0.075 * (0.4 + 0.6 * c_env)
		# Melody in eighth-note steps over two bars.
		var m_idx: int = int(floor(beat_pos / step_beats)) % melody_steps.size()
		var m_note: int = int(melody_steps[m_idx])
		if m_note > 0:
			var mf: float = 440.0 * pow(2.0, (float(m_note) - 69.0) / 12.0)
			var m_env: float = pow(1.0 - fposmod(beat_pos / step_beats, 1.0), 1.2)
			var ph: float = mf * tt
			var tri: float = 4.0 * absf(fposmod(ph, 1.0) - 0.5) - 1.0
			s += (tri * 0.16 + sin(TAU * ph) * 0.06) * m_env
		# Soft hi-hat tick on every beat.
		var hat_env: float = pow(1.0 - fposmod(in_bar, 0.5) / 0.12, 2.0) if fposmod(in_bar, 0.5) < 0.12 else 0.0
		s += _next_white() * 0.06 * hat_env
		out[i] = clampf(s * 0.56, -1.0, 1.0)
	# Short fade at the loop seam to avoid clicks.
	var fade_n: int = int(0.02 * rate)
	for i in fade_n:
		var a: float = float(i) / float(fade_n)
		out[i] *= a
		out[n - 1 - i] *= a
	return _make_wav_from(out, rate, true)
