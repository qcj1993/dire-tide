extends Node
## 程序化音效总表。
##
## 为什么全部现场合成、不用 .wav 素材：
##   ① 一次性合成 13 个音不到 10 万采样，启动耗时 <30ms，但能省下几十 MB 素材；
##   ② 音色可以跟着技能颜色 / 装备属性一起调，改一个常数就换味道；
##   ③ 不用为"商用授权"提心吊胆。
##
## 合成约定：每个音都是"频率包络 + 幅度包络"的解析式。
## 频率做扫频时必须积分成相位，直接乘 t 会得到错误的音高走向
## （听起来像"滑音滑到一半卡住"），所以下面统一走 _ph_exp / _ph_lin。

const RATE := 22050
const VOICES := 14
## 同名音效的最小间隔，防止一次 AOE 打死 6 只兵时叠出爆音
const MIN_GAP := 0.040

var enabled := true
var _bank: Dictionary = {}                      # id -> AudioStreamWAV
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last: Dictionary = {}                      # id -> 上次播放的引擎时间

var _seed := 1


# ---------------------------------------------------------------- 生命周期
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_build_bank()
	# 验收用：--sfx 打印每个音的字节数与峰值。
	# 合成最容易犯的错不是报错，而是"成了但全是静音"——波形画错一个符号
	# 振幅就是 0，引擎完全不吭声，只有量一下峰值才能发现。
	for a in OS.get_cmdline_user_args():
		if a == "--sfx":
			for id: String in _bank:
				var w: AudioStreamWAV = _bank[id]
				var peak := 0
				var sq := 0
				var i := 0
				while i < w.data.size():
					var v := w.data.decode_s16(i)
					peak = maxi(peak, absi(v))
					sq += v * v
					i += 2
				var rms := int(sqrt(float(sq) / maxf(1.0, float(w.data.size() / 2))))
				print("[SFX] %-8s %6d B  %.2fs  peak=%5d rms=%5d" % [
					id, w.data.size(), w.get_length(), peak, rms])
			enabled = false


func _build_bank() -> void:
	_bank["hit"] = _synth(0.10, func(t: float, _d: float) -> float:
		var body := sin(_ph_exp(t, 250.0, 24.0)) * 0.75
		var crack := _noise() * exp(-t * 46.0) * 0.70
		return (body + crack) * exp(-t * 26.0) * 0.85)

	_bank["fire"] = _synth(0.075, func(t: float, _d: float) -> float:
		return sin(_ph_lin(t, 640.0, 1020.0, 0.075)) * exp(-t * 26.0) * 0.34)

	_bank["kill"] = _synth(0.24, func(t: float, _d: float) -> float:
		var a := sin(TAU * 659.25 * t) * exp(-t * 13.0) * 0.48
		var b := 0.0
		if t > 0.055:
			b = sin(TAU * 987.77 * (t - 0.055)) * exp(-(t - 0.055) * 12.0) * 0.42
		return a + b)

	_bank["hurt"] = _synth(0.20, func(t: float, _d: float) -> float:
		var sq := signf(sin(_ph_exp(t, 360.0, 11.0))) * 0.34
		var ns := _noise() * exp(-t * 30.0) * 0.30
		return (sq + ns) * exp(-t * 15.0))

	_bank["nova"] = _synth(0.52, func(t: float, _d: float) -> float:
		var whoosh := _noise() * exp(-t * 9.0) * 0.46
		var thump := sin(_ph_exp(t, 150.0, 8.0)) * exp(-t * 7.0) * 0.55
		var shimmer := sin(_ph_lin(t, 1250.0, 2700.0, 0.52)) * exp(-t * 11.0) * 0.20
		return (whoosh + thump + shimmer) * 0.95)

	_bank["shield"] = _synth(0.42, func(t: float, _d: float) -> float:
		var base := sin(_ph_lin(t, 300.0, 780.0, 0.42))
		var harm := sin(_ph_lin(t, 450.0, 1170.0, 0.42)) * 0.28
		return (base + harm) * exp(-t * 7.0) * 0.42)

	_bank["stone"] = _synth(0.48, func(t: float, _d: float) -> float:
		var rumble := sin(TAU * 62.0 * t) * exp(-t * 6.0) * 0.62
		var grit := _noise() * exp(-t * 13.0) * 0.46
		var crack := _noise() * exp(-t * 60.0) * 0.40
		return rumble + grit + crack)

	_bank["deposit"] = _synth(0.17, func(t: float, _d: float) -> float:
		return sin(_ph_lin(t, 430.0, 940.0, 0.17)) * exp(-t * 15.0) * 0.40)

	_bank["buy"] = _synth(0.28, func(t: float, _d: float) -> float:
		var f := 783.99
		var local := t
		if t >= 0.14:
			f = 1318.51
			local = t - 0.14
		elif t >= 0.07:
			f = 1046.50
			local = t - 0.07
		return sin(TAU * f * t) * exp(-local * 13.0) * 0.40)

	_bank["deny"] = _synth(0.15, func(t: float, _d: float) -> float:
		return signf(sin(TAU * 185.0 * t)) * exp(-t * 17.0) * 0.32)

	_bank["geyser"] = _synth(0.60, func(t: float, _d: float) -> float:
		# 先"憋"后"炸"：幅度包络自带 attack，才不会一上来就是噪声墙
		var rise := 1.0 - exp(-t * 38.0)
		var fall := exp(-t * 5.2)
		var ns := _noise() * 0.62
		var body := sin(_ph_lin(t, 220.0, 90.0, 0.60)) * 0.34
		return (ns + body) * rise * fall)

	_bank["roar"] = _synth(0.95, func(t: float, _d: float) -> float:
		var sub := sin(TAU * 57.0 * t) * 0.55
		var buzz := signf(sin(TAU * 86.0 * t)) * 0.24
		var grit := _noise() * 0.34
		# 一点慢速抖动，让"吼"有起伏而不是一条平直的嗡嗡声
		var wob := 1.0 + 0.16 * sin(TAU * 5.5 * t)
		return (sub + buzz + grit) * wob * (1.0 - exp(-t * 15.0)) * exp(-t * 2.3) * 0.9)

	_bank["win"] = _synth(1.55, func(t: float, _d: float) -> float:
		# 大三和弦琶音 + 长尾铺底，收尾必须"亮"，否则打完一局像断电
		var notes := [523.25, 659.25, 783.99, 1046.50]
		var out := 0.0
		for i in notes.size():
			var st := float(i) * 0.115
			if t >= st:
				out += sin(TAU * float(notes[i]) * (t - st)) * exp(-(t - st) * 3.6) * 0.30
		out += sin(TAU * 261.63 * t) * exp(-t * 1.9) * 0.18
		out += sin(TAU * 392.00 * t) * exp(-t * 2.2) * 0.12
		return out * 0.9)

	_bank["lose"] = _synth(1.25, func(t: float, _d: float) -> float:
		var notes := [440.0, 349.23, 261.63]
		var out := 0.0
		for i in notes.size():
			var st := float(i) * 0.20
			if t >= st:
				out += sin(TAU * float(notes[i]) * (t - st)) * exp(-(t - st) * 3.0) * 0.30
		out += sin(TAU * 110.0 * t) * exp(-t * 2.0) * 0.22
		return out)


# ---------------------------------------------------------------- 对外接口
func play(id: String, vol_db := 0.0, pitch := 1.0) -> void:
	if not enabled:
		return
	if not _bank.has(id):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _last.has(id) and now - float(_last[id]) < MIN_GAP:
		return
	_last[id] = now
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _bank[id]
	p.volume_db = vol_db
	p.pitch_scale = clampf(pitch, 0.55, 1.8)
	p.play()


## 一局之内会响几千次的那几个音，给一点随机音高，
## 否则同样的波形叠起来会听出"电子味"的机械重复。
func play_var(id: String, vol_db := 0.0, spread := 0.06) -> void:
	play(id, vol_db, 1.0 + randf_range(-spread, spread))


# ---------------------------------------------------------------- 合成内核
func _synth(dur: float, f: Callable) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(RATE)
		var v: float = clampf(f.call(t, dur), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 31000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.loop_mode = AudioStreamWAV.LOOP_DISABLED
	w.data = data
	return w


## 指数扫频的相位（∫ f0·e^{-kt} dt）。命中/受伤这类"砸下去"的音必须用它，
## 直接 sin(f0·t) 会得到一个恒定音高外加噼啪相位跳变。
func _ph_exp(t: float, f0: float, k: float) -> float:
	return TAU * f0 / k * (1.0 - exp(-k * t))


## 线性扫频的相位（∫ (f0 + (f1-f0)·t/d) dt）
func _ph_lin(t: float, f0: float, f1: float, dur: float) -> float:
	if dur <= 0.0:
		return TAU * f0 * t
	return TAU * (f0 * t + (f1 - f0) * t * t / (2.0 * dur))


## 确定性伪随机噪声。用 LCG 而不是 randf()，是为了每次启动听到的爆音完全一致
## ——调试时"这次声音不对"才有意义。
func _noise() -> float:
	_seed = (_seed * 1103515245 + 12345) & 0x7fffffff
	return float(_seed) / float(0x3fffffff) - 1.0
