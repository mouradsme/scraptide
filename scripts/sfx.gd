extends Node
## Autoload "Sfx": every sound and the music loop are synthesised at start-up,
## so the game ships with no audio files.

const RATE := 22050
const VOLUME := {"tick": -10.0, "click": -8.0, "hop": -5.0, "land": -6.0, "dmg": -7.0, "bump": -6.0, "launch": -4.0, "boom": 0.0, "boom_big": 1.0}

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var music: AudioStreamPlayer
var muted := false
var music_on := true
var _music_stream: AudioStreamWAV
var _thread: Thread


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	music = AudioStreamPlayer.new()
	music.volume_db = -15.0
	add_child(music)
	_build_sfx()
	if not "--nomusic" in OS.get_cmdline_user_args():
		_thread = Thread.new()
		_thread.start(_build_music)


func _exit_tree() -> void:
	if _thread and _thread.is_started():
		_thread.wait_to_finish()


func play(n: String, pitch_jitter: float = 0.06, vol_db: float = 0.0) -> void:
	if muted or not _streams.has(n):
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _streams[n]
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.volume_db = VOLUME.get(n, -3.0) + vol_db
	p.play()


func set_music(on: bool) -> void:
	music_on = on
	if on and _music_stream and not music.playing:
		music.play()
	elif not on:
		music.stop()


# ------------------------------------------------------------------ synthesis
static func _wav(buf: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = buf.size()
	return w


static func _buf(secs: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(secs * RATE))
	return b


## Explosion: filtered noise + falling sub thump.
static func _boom(secs: float, low: float, bright: float) -> PackedFloat32Array:
	var b := _buf(secs)
	var lp := 0.0
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := randf() * 2.0 - 1.0
		var cut := bright * exp(-t * 4.0) + 0.02
		lp += (n - lp) * clampf(cut, 0.0, 1.0)
		var f := low * (1.0 + 2.5 * exp(-t * 12.0))
		ph += TAU * f / RATE
		var thump := sin(ph) * exp(-t * 7.0)
		b[i] = (lp * 1.6 * exp(-t * 3.2) + thump * 0.9) * minf(1.0, t * 400.0)
	return b


static func _sweep(secs: float, f0: float, f1: float, shape: String = "sine", decay: float = 4.0, vib: float = 0.0) -> PackedFloat32Array:
	var b := _buf(secs)
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var k := t / secs
		var f := lerpf(f0, f1, k) * (1.0 + vib * sin(t * 40.0))
		ph += f / RATE
		var x := 0.0
		match shape:
			"sine":
				x = sin(ph * TAU)
			"square":
				x = 0.6 if fmod(ph, 1.0) < 0.5 else -0.6
			"saw":
				x = (fmod(ph, 1.0) * 2.0 - 1.0) * 0.7
			"tri":
				x = (absf(fmod(ph, 1.0) * 4.0 - 2.0) - 1.0)
		b[i] = x * exp(-t * decay) * minf(1.0, t * 300.0)
	return b


static func _notes(freqs: Array, each: float, shape: String = "square", decay: float = 6.0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for f in freqs:
		out.append_array(_sweep(each * 1.6, f, f, shape, decay))
	# overlap-free simple concat with short tails
	return out


static func _noise(secs: float, cutoff: float, decay: float, hp: bool = false) -> PackedFloat32Array:
	var b := _buf(secs)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := randf() * 2.0 - 1.0
		lp += (n - lp) * cutoff
		var v := (n - lp) if hp else lp
		b[i] = v * exp(-t * decay) * minf(1.0, t * 200.0)
	return b


static func _mix(a: PackedFloat32Array, b: PackedFloat32Array, gb: float = 1.0) -> PackedFloat32Array:
	var out := a.duplicate()
	if b.size() > out.size():
		out.resize(b.size())
	for i in b.size():
		out[i] += b[i] * gb
	return out


func _build_sfx() -> void:
	var s := {}
	s.boom = _boom(0.9, 55.0, 0.35)
	s.boom_big = _boom(1.4, 42.0, 0.5)
	s.boom_small = _boom(0.4, 90.0, 0.6)
	s.launch = _mix(_sweep(0.35, 180, 520, "saw", 6.0), _noise(0.35, 0.25, 7.0, true), 0.4)
	s.hop = _sweep(0.2, 260, 620, "tri", 9.0)
	s.land = _mix(_sweep(0.15, 120, 60, "sine", 18.0), _noise(0.12, 0.1, 25.0), 0.6)
	s.splash = _mix(_noise(0.8, 0.5, 4.0, true), _sweep(0.25, 600, 1400, "sine", 12.0), 0.25)
	s.pickup = _notes([880.0, 1108.7, 1318.5, 1760.0], 0.06, "square", 14.0)
	s.bad = _sweep(0.5, 420, 110, "saw", 4.0, 0.08)
	s.zap = _mix(_sweep(0.3, 1400, 300, "square", 8.0, 0.2), _noise(0.3, 0.6, 9.0, true), 0.3)
	s.blink = _mix(_sweep(0.18, 1600, 300, "sine", 6.0), _sweep(0.25, 300, 1800, "sine", 8.0), 0.6)
	s.hook = _mix(_sweep(0.25, 900, 1300, "square", 14.0), _noise(0.2, 0.3, 12.0, true), 0.5)
	s.well = _sweep(1.2, 140, 50, "sine", 1.5, 0.35)
	s.siren = _notes([740.0, 554.0, 740.0, 554.0], 0.14, "square", 3.0)
	s.tick = _sweep(0.04, 1500, 1500, "sine", 60.0)
	s.click = _sweep(0.06, 900, 1200, "tri", 40.0)
	s.lock = _notes([660.0, 990.0], 0.07, "tri", 12.0)
	s.ko = _mix(_sweep(0.8, 500, 60, "saw", 3.0, 0.1), _noise(0.6, 0.2, 5.0), 0.4)
	s.win = _notes([523.3, 659.3, 784.0, 1046.5, 784.0, 1046.5], 0.11, "square", 5.0)
	s.turn = _mix(_sweep(0.6, 880, 880, "sine", 5.0), _sweep(0.6, 1320, 1320, "sine", 7.0), 0.4)
	s.dmg = _mix(_sweep(0.12, 300, 140, "square", 20.0), _noise(0.1, 0.4, 30.0, true), 0.5)
	s.heal = _notes([523.3, 784.0, 1046.5], 0.07, "tri", 10.0)
	s.ward = _sweep(0.5, 300, 900, "sine", 4.0, 0.15)
	s.freeze = _mix(_noise(0.5, 0.8, 6.0, true), _sweep(0.4, 2400, 1800, "sine", 8.0), 0.4)
	s.bump = _sweep(0.12, 160, 90, "sine", 20.0)
	s.go = _notes([523.3, 784.0], 0.09, "square", 7.0)
	s.thud = _sweep(0.2, 90, 40, "sine", 12.0)
	s.crash = _mix(_noise(0.5, 0.35, 6.0), _sweep(0.3, 220, 70, "square", 9.0), 0.5)
	s.shatter = _mix(_noise(0.6, 0.9, 5.0, true), _notes([2637.0, 3136.0, 2349.0, 3520.0], 0.05, "sine", 18.0), 0.35)
	for k in s:
		_streams[k] = _wav(s[k])


func _build_music() -> void:
	# A little sea-shanty-ish loop in A minor: Am F C G, 104 bpm, 8 bars.
	var bpm := 104.0
	var beat := 60.0 / bpm
	var bars := 8
	var total := int(bars * 4 * beat * RATE)
	var out := PackedFloat32Array()
	out.resize(total)
	var roots := [220.0, 174.61, 261.63, 196.0, 220.0, 174.61, 146.83, 164.81]
	var thirds := [1.189, 1.26, 1.26, 1.26, 1.189, 1.26, 1.189, 1.26]
	var lp := 0.0
	var pad_ph := [0.0, 0.0, 0.0]
	var bass_ph := 0.0
	var arp_ph := 0.0
	for i in total:
		var t := float(i) / RATE
		var b := t / beat
		var bar := int(b / 4.0) % bars
		var in_beat := fmod(b, 1.0)
		var root: float = roots[bar]
		# pad: soft detuned triangle chord, low-passed
		var pad := 0.0
		var freqs := [root, root * thirds[bar], root * 1.498]
		for k in 3:
			pad_ph[k] += freqs[k] * (1.0 + 0.003 * k) / RATE
			pad += absf(fmod(pad_ph[k], 1.0) * 4.0 - 2.0) - 1.0
		lp += (pad - lp) * 0.08
		# bass: plucked root on 8ths
		var e8 := fmod(b * 2.0, 1.0)
		var bf: float = root * 0.5 * (1.0 if int(b * 2.0) % 4 != 3 else 1.498)
		bass_ph += bf / RATE
		var bass := (absf(fmod(bass_ph, 1.0) * 4.0 - 2.0) - 1.0) * exp(-e8 * 4.0)
		# arp on 16ths
		var s16 := int(b * 4.0)
		var arp_notes := [1.0, 1.498, 2.0, thirds[bar] * 2.0]
		var af: float = root * 2.0 * arp_notes[s16 % 4]
		arp_ph += af / RATE
		var e16 := fmod(b * 4.0, 1.0)
		var arp := (0.5 if fmod(arp_ph, 1.0) < 0.5 else -0.5) * exp(-e16 * 9.0)
		# drums
		var beat_i := int(b) % 4
		var kick := 0.0
		if beat_i == 0 or beat_i == 2:
			kick = sin(TAU * (50.0 + 90.0 * exp(-in_beat * 30.0)) * in_beat * beat) * exp(-in_beat * 9.0)
		var hat := 0.0
		var off := fmod(b + 0.5, 1.0)
		hat = (randf() * 2.0 - 1.0) * exp(-off * 40.0) * 0.18
		var snare := 0.0
		if beat_i == 1 or beat_i == 3:
			snare = (randf() * 2.0 - 1.0) * exp(-in_beat * 14.0) * 0.35
		out[i] = lp * 0.16 + bass * 0.32 + arp * 0.07 + kick * 0.5 + hat + snare
	_music_stream = _wav(out, true)
	call_deferred("_music_ready")


func _music_ready() -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	music.stream = _music_stream
	if music_on:
		music.play()
