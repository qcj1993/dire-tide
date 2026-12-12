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

const SETTINGS_PATH := "user://settings.cfg"

var enabled := true
var muted := false
var _bg_paused := false       # 应用切后台：独立于玩家静音的一层暂停
var _bank: Dictionary = {}                      # id -> AudioStreamWAV
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last: Dictionary = {}                      # id -> 上次播放的引擎时间
var _mus: AudioStreamPlayer                     # 环境底噪：单声道、常驻
var _bgm_fade: Tween                            # 底噪的淡入/淡出 tween，重开时要能接管

var _seed := 1


# ---------------------------------------------------------------- 生命周期
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_mus = AudioStreamPlayer.new()
	_mus.bus = "Master"
	_mus.volume_db = -26.0
	add_child(_mus)
	_build_bank()
	_load_settings()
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

	# 投手吐糖球：湿、短、带一点气流噪声。
	# 和玩家的 "fire" 必须在音色上完全分开 —— 玩家靠声音判断"有东西飞过来"，
	# 两个音如果都是清脆的高频，就分不清是自己在打还是被打。
	_bank["spit"] = _synth(0.16, func(t: float, _d: float) -> float:
		var body := sin(_ph_lin(t, 420.0, 190.0, 0.16)) * exp(-t * 22.0) * 0.40
		var wet := _noise() * exp(-t * 34.0) * 0.30
		return body + wet)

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

	# 糖霜新星：低频炸开 + 一串高频沙沙（糖粒撒出去的质感）
	_bank["nova"] = _synth(0.52, func(t: float, _d: float) -> float:
		var whoosh := _noise() * exp(-t * 9.0) * 0.46
		var thump := sin(_ph_exp(t, 150.0, 8.0)) * exp(-t * 7.0) * 0.55
		var shimmer := sin(_ph_lin(t, 1250.0, 2700.0, 0.52)) * exp(-t * 11.0) * 0.20
		var sugar := _noise() * exp(-t * 22.0) * 0.16
		return (whoosh + thump + shimmer + sugar) * 0.95)

	_bank["shield"] = _synth(0.42, func(t: float, _d: float) -> float:
		var base := sin(_ph_lin(t, 300.0, 780.0, 0.42))
		var harm := sin(_ph_lin(t, 450.0, 1170.0, 0.42)) * 0.28
		return (base + harm) * exp(-t * 7.0) * 0.42)

	_bank["stone"] = _synth(0.48, func(t: float, _d: float) -> float:
		var rumble := sin(TAU * 62.0 * t) * exp(-t * 6.0) * 0.62
		var grit := _noise() * exp(-t * 13.0) * 0.46
		var crack := _noise() * exp(-t * 60.0) * 0.40
		return rumble + grit + crack)

	# 连携「焦糖脆裂」：糖壳碎开的清脆崩裂——高频金属感瞬态 + 下滑的玻璃碎尾。
	# 和 stone 的闷响拉开：闷响是"砸下去"，这个是"碎开来"。
	_bank["shatter"] = _synth(0.34, func(t: float, _d: float) -> float:
		var crack := _noise() * exp(-t * 42.0) * 0.52
		var glass := sin(_ph_lin(t, 2400.0, 620.0, 0.30)) * exp(-t * 12.0) * 0.34
		var chime := sin(_ph_lin(t, 3200.0, 1800.0, 0.22)) * exp(-t * 20.0) * 0.18
		return crack + glass + chime)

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
	if not enabled or muted:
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


# ---------------------------------------------------------------- 环境底噪
## 一段 12 秒的暗色长音，循环播放。
##
## 三个决定：
##   ① 只放 55/82.5/110 Hz 三个低频分音。这局的画面是暗调糖沼，
##      高频铺底会立刻变成"网页背景音乐"，低频才像场地在呼吸。
##   ② 所有频率都是 0.5 Hz 的整数倍 —— 12 秒里正好走完整数个周期，
##      循环点零跳变，不需要淡入淡出就不会"咔"一声。
##   ③ 生成放到首帧之后（call_deferred + 一帧等待）：40 万采样写进
##      AudioStreamWAV 要 100ms 级的时间，塞在 _ready 里会让开场白屏一下。
func start_bgm() -> void:
	if _mus == null:
		return
	# 关键：不能只看 _mus.playing。结算时 stop_bgm 起的淡出 tween 被慢动作
	# time_scale=0.35 拖长，玩家快速点"再来一局"时 _mus 还 playing，
	# 若直接 return，那个残留 tween 随后会把 BGM stop 掉 —— 新一局永久静音。
	# 所以先把未跑完的淡出接管掉，再无条件重新淡入。
	if _bgm_fade != null and _bgm_fade.is_valid():
		_bgm_fade.kill()
	_bgm_fade = null
	if _mus.stream == null or _mus.stream.data.is_empty():
		_build_music_deferred()
		return
	_mus.play()                       # 已在播也无害：Godot 对同一 stream 的 play 是幂等的
	_mus.volume_db = -46.0
	_bgm_fade = create_tween()
	_bgm_fade.tween_property(_mus, "volume_db", -26.0, 1.5)


func stop_bgm(fade := 0.8) -> void:
	if _mus == null or not _mus.playing:
		return
	if _bgm_fade != null and _bgm_fade.is_valid():
		_bgm_fade.kill()
	_bgm_fade = create_tween()
	_bgm_fade.tween_property(_mus, "volume_db", -60.0, fade)
	_bgm_fade.tween_callback(_mus.stop)


func _build_music_deferred() -> void:
	if _mus.stream != null:
		return
	# 先占位，避免同一帧里被重复调用两次生成
	_mus.stream = AudioStreamWAV.new()
	await get_tree().process_frame
	await get_tree().process_frame
	var w := _synth_music(12.0)
	_mus.stream = w
	_mus.play()
	print("[BGM] ready %.2fs loop=%d loop_end=%d" % [w.get_length(), w.loop_mode, w.loop_end])
	_mus.volume_db = -46.0
	_bgm_fade = create_tween()
	_bgm_fade.tween_property(_mus, "volume_db", -26.0, 3.0)


func _synth_music(dur: float) -> AudioStreamWAV:
	# 底噪单独用 16kHz：这一层只有 200Hz 以下的三个分音，
	# 22k 采样纯属浪费 —— 降下来生成时间从 ~300ms 掉到 ~110ms，
	# 那 300ms 是卡在开场第一秒里的，玩家能明显感觉到顿一下。
	const MRATE := 16000
	var n := int(MRATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	# 三个分音各自的缓慢起伏（周期 dur / dur·2 / dur·3），让长音"活"着但不抢拍
	for i in n:
		var t := float(i) / float(MRATE)
		var v := 0.0
		v += sin(TAU * 55.0 * t) * (0.46 + 0.16 * sin(TAU * t / dur))
		v += sin(TAU * 82.5 * t) * (0.28 + 0.12 * sin(TAU * (t / dur * 2.0) + 1.7))
		v += sin(TAU * 110.0 * t + 0.8) * (0.18 + 0.10 * sin(TAU * (t / dur * 3.0) + 3.1))
		# 整体呼吸：这一层决定它像"场地"还是像"警报"
		v *= 0.62 + 0.38 * sin(TAU * (t / dur * 2.0) - 1.2) * 0.5 + 0.19
		data.encode_s16(i * 2, int(clampf(v * 0.5, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MRATE
	w.stereo = false
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	w.data = data
	return w


# ---------------------------------------------------------------- 全局开关
## 静音走 stream_paused 而不是把音量拧到 -80dB：
## 暂停后不再解码，地铁上戴耳机玩也能真的省电；恢复时也不需要重新起播。
## 两个独立开关：玩家主动静音（写盘）与应用切后台（不写盘）。
## 用 _apply_pause 统一计算，才不会出现"回前台把玩家关掉的声音又打开"这种串台。
func set_muted(v: bool) -> void:
	if muted == v:
		return
	muted = v
	if v:
		for p in _players:
			p.stop()          # 已经在响的那几个音立刻掐掉，否则要等它们自然结束
	_apply_pause()
	_save_settings()


## 应用切后台：暂停音频解码省电，回前台恢复；不改玩家自己的静音偏好。
func set_bg_paused(v: bool) -> void:
	if _bg_paused == v:
		return
	_bg_paused = v
	_apply_pause()


func _apply_pause() -> void:
	var silenced := muted or _bg_paused
	for p in _players:
		p.stream_paused = silenced
	if _mus != null:
		_mus.stream_paused = silenced


# ---- 设置持久化：静音是偏好，重开游戏必须还在 ----
func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	muted = bool(cfg.get_value("audio", "muted", false))
	_apply_pause()
	print("[Sfx] 读取静音偏好 muted=", muted)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "muted", muted)
	var err := cfg.save(SETTINGS_PATH)
	if err != OK:
		push_warning("[Sfx] 静音偏好写入失败 err=%d" % err)


## 触感：只在"这一下值得提醒"的时刻调，别拿它当命中的常驻反馈。
## 手机上每一下攻击都震，一分钟就让人想把手机扔了。
func vibrate(ms: int) -> void:
	if muted:
		return
	if OS.get_name() != "iOS" and OS.get_name() != "Android":
		return
	Input.vibrate_handheld(clampi(ms, 10, 800))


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
