extends Node
## Звук гри: музика з плавним переходом, фонова атмосфера й короткі звуки.
##
## Реєстр — data/audio.json (дані окремо від коду): щоб замінити звук, досить
## підмінити файл або шлях. Гучність — три шини (Music, SFX, Ambience, див.
## default_bus_layout.tres); повзунки в «Налаштуваннях» пишуть у Session.settings.
## Приклад: Audio.play_sfx("seal_stamp"), Audio.play_music("peace").

const BUSES := {"Music": "music_volume", "SFX": "sfx_volume", "Ambience": "ambience_volume"}
const POOL_SIZE := 8
const FADE := 2.0

var registry: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _music: Array[AudioStreamPlayer] = []  # два програвачі для переходу
var _music_active := 0
var _music_id := ""
var _ambience: AudioStreamPlayer
var _ambience_id := ""
var _cache: Dictionary = {}
var _duck_db := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var f := FileAccess.open("res://data/audio.json", FileAccess.READ)
	if f != null:
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			registry = parsed
	for i in POOL_SIZE:
		_pool.append(_player("SFX"))
	for i in 2:
		_music.append(_player("Music"))
	_ambience = _player("Ambience")
	apply_settings()


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


## Гучність шин із Session.settings (0..1) і загальне «Без звуку».
func apply_settings() -> void:
	var s: Dictionary = Session.settings
	for bus: String in BUSES:
		var idx := AudioServer.get_bus_index(bus)
		if idx < 0:
			continue
		var v := clampf(float(s.get(BUSES[bus], 0.8)), 0.0, 1.0)
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(idx, v <= 0.001)
	AudioServer.set_bus_mute(0, bool(s.get("mute", false)))


func _stream(path: String, looped: bool = false) -> AudioStream:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	var st: AudioStream = _cache[path]
	if looped and st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	return st


## Короткий звук за id з реєстру: випадкова варіація й легкий розкид висоти.
func play_sfx(id: String, volume_db: float = 0.0) -> void:
	var e: Dictionary = (registry.get("sfx", {}) as Dictionary).get(id, {})
	var files: Array = e.get("files", [])
	if files.is_empty():
		return
	var stream := _stream(str(files[randi() % files.size()]))
	if stream == null:
		return
	var p: AudioStreamPlayer = null
	for q in _pool:
		if not q.playing:
			p = q
			break
	if p == null:
		p = _pool[0]
		_pool.push_back(_pool.pop_front())
	var spread := float(e.get("pitch", 0.0))
	p.stream = stream
	p.volume_db = float(e.get("volume_db", 0.0)) + volume_db
	p.pitch_scale = 1.0 + randf_range(-spread, spread)
	p.play()


## Музика за id: плавний перехід; той самий трек не перезапускається.
## Якщо трека ще немає в реєстрі, поточна музика плавно стихає.
func play_music(id: String, fade: float = FADE) -> void:
	if id == _music_id:
		return
	_music_id = id
	var e: Dictionary = (registry.get("music", {}) as Dictionary).get(id, {})
	var stream := _stream(str(e.get("file", "")), true) if e.has("file") else null
	var old := _music[_music_active]
	_fade(old, -60.0, fade, true)
	if stream == null:
		return
	_music_active = 1 - _music_active
	var p := _music[_music_active]
	p.stream = stream
	p.volume_db = -60.0
	p.play()
	_fade(p, float(e.get("volume_db", 0.0)) + _duck_db, fade, false)


func stop_music(fade: float = FADE) -> void:
	play_music("", fade)


## Приглушити музику, поки відкритий лист чи бій (-6 дБ).
func duck(on: bool) -> void:
	var target := -6.0 if on else 0.0
	if is_equal_approx(target, _duck_db):
		return
	var diff := target - _duck_db
	_duck_db = target
	var p := _music[_music_active]
	if p.playing:
		_fade(p, p.volume_db + diff, 0.4, false)


func play_ambience(id: String, fade: float = FADE) -> void:
	if id == _ambience_id:
		return
	_ambience_id = id
	var e: Dictionary = (registry.get("ambience", {}) as Dictionary).get(id, {})
	var stream := _stream(str(e.get("file", "")), true) if e.has("file") else null
	if stream == null:
		_fade(_ambience, -60.0, fade, true)
		return
	_ambience.stream = stream
	_ambience.volume_db = -60.0
	_ambience.play()
	_fade(_ambience, float(e.get("volume_db", 0.0)), fade, false)


## Трек для екрана з розділу screens реєстру.
func music_for(screen: String) -> void:
	play_music(str((registry.get("screens", {}) as Dictionary).get(screen, "")))


var _tweens := {}


func _fade(p: AudioStreamPlayer, to_db: float, time: float, stop_after: bool) -> void:
	# Новий перехід скасовує попередній на тому ж програвачі (інакше давнє «стихнути й зупинити»
	# вимкне трек, який щойно знову запустили).
	if _tweens.has(p) and (_tweens[p] as Tween).is_valid():
		(_tweens[p] as Tween).kill()
	var tw := create_tween()
	_tweens[p] = tw
	tw.tween_property(p, "volume_db", to_db, time)
	if stop_after:
		tw.tween_callback(p.stop)


func _notification(what: int) -> void:
	# Android: застосунок згорнули — тиша; повернули — звук як у налаштуваннях.
	if what == NOTIFICATION_APPLICATION_PAUSED:
		AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		apply_settings()
