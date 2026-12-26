class_name AudioManager
extends Node
## Manages looping BGM, pooled SFX playback, and mobile haptics.
## Reads audio/haptics settings from AppContainer.player_state and reacts to EventBus.

const BGM_PATH: String = "res://assets/audio/bgm_cozy_pond.wav"
const BGM_BUMPER_HARVEST_PATH: String = "res://assets/audio/bgm_bumper_harvest.wav"
const SFX_PATHS: Dictionary = {
	"cast": "res://assets/audio/sfx_cast.wav",
	"splash": "res://assets/audio/sfx_splash.wav",
	"bite": "res://assets/audio/sfx_bite.wav",
	"reel_tick": "res://assets/audio/sfx_reel_tick.wav",
	"catch_success": "res://assets/audio/sfx_catch_success.wav",
	"catch_legendary": "res://assets/audio/sfx_catch_legendary.wav",
	"escape": "res://assets/audio/sfx_escape.wav",
	"coin": "res://assets/audio/sfx_coin.wav",
	"level_up": "res://assets/audio/sfx_level_up.wav",
	"ui_click": "res://assets/audio/sfx_ui_click.wav",
}
const SFX_POOL_SIZE: int = 8

var _bgm_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_index: int = 0
var _sfx_cache: Dictionary = {}
var _music_vol: float = 0.7
var _sfx_vol: float = 0.85
var _haptics_enabled: bool = true
var _last_coins: int = 0
var _cozy_bgm_stream: AudioStream = null
var _harvest_bgm_stream: AudioStream = null
var _is_bumper_harvest_bgm: bool = false


func _ready() -> void:
	_setup_players()
	_preload_sfx()
	_preload_bgm()
	_apply_player_settings()
	_connect_signals()
	_is_bumper_harvest_bgm = AppContainer.is_bumper_harvest()
	_start_bgm()


func _setup_players() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BgmPlayer"
	_bgm_player.bus = &"Master"
	add_child(_bgm_player)

	for i: int in range(SFX_POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		player.bus = &"Master"
		add_child(player)
		_sfx_pool.append(player)


func _preload_sfx() -> void:
	for sfx_name: String in SFX_PATHS.keys():
		var path: String = String(SFX_PATHS[sfx_name])
		if ResourceLoader.exists(path):
			var stream: AudioStream = load(path) as AudioStream
			if stream != null:
				_sfx_cache[sfx_name] = stream


func _preload_bgm() -> void:
	_cozy_bgm_stream = _load_looping_wav(BGM_PATH)
	_harvest_bgm_stream = _load_looping_wav(BGM_BUMPER_HARVEST_PATH)


func _load_looping_wav(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var stream: AudioStream = load(path) as AudioStream
	if stream == null:
		return null
	if stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
	return stream


func _start_bgm() -> void:
	var stream: AudioStream = _harvest_bgm_stream if _is_bumper_harvest_bgm else _cozy_bgm_stream
	if stream == null:
		stream = _cozy_bgm_stream
	if stream == null:
		return
	_bgm_player.stream = stream
	_update_bgm_volume()
	if _music_vol > 0.001:
		_bgm_player.play()


## Switches BGM cleanly between cozy pond loop and Bumper Harvest 140 BPM hyper loop.
func set_bumper_harvest_music(active: bool) -> void:
	var target_stream: AudioStream = _harvest_bgm_stream if active else _cozy_bgm_stream
	if target_stream == null:
		target_stream = _cozy_bgm_stream
	var changed: bool = (_is_bumper_harvest_bgm != active)
	_is_bumper_harvest_bgm = active
	if _bgm_player == null or target_stream == null:
		return
	if not changed and _bgm_player.stream == target_stream:
		if _music_vol > 0.001 and not _bgm_player.playing:
			_bgm_player.play()
		return
	_bgm_player.stream = target_stream
	_update_bgm_volume()
	if _music_vol > 0.001:
		_bgm_player.play()
	elif _bgm_player.playing:
		_bgm_player.stop()


func _apply_player_settings() -> void:
	if AppContainer.player_state == null:
		return
	_last_coins = AppContainer.player_state.coins
	_update_from_settings(AppContainer.player_state.settings)


func _update_from_settings(settings: Dictionary) -> void:
	_music_vol = clampf(float(settings.get("music_vol", 0.7)), 0.0, 1.0)
	_sfx_vol = clampf(float(settings.get("sfx_vol", 0.85)), 0.0, 1.0)
	_haptics_enabled = bool(settings.get("haptics_enabled", true))
	_update_bgm_volume()
	if _bgm_player != null:
		if _music_vol <= 0.001 and _bgm_player.playing:
			_bgm_player.stop()
		elif _music_vol > 0.001 and not _bgm_player.playing and _bgm_player.stream != null:
			_bgm_player.play()


func _update_bgm_volume() -> void:
	if _bgm_player == null:
		return
	if _music_vol <= 0.001:
		_bgm_player.volume_db = -80.0
	else:
		_bgm_player.volume_db = linear_to_db(_music_vol * 0.45)


func _connect_signals() -> void:
	EventBus.cast_started.connect(_on_cast_started)
	EventBus.bite_triggered.connect(_on_bite_triggered)
	EventBus.fish_caught.connect(_on_fish_caught)
	EventBus.fish_escaped.connect(_on_fish_escaped)
	EventBus.coins_changed.connect(_on_coins_changed)
	EventBus.level_up.connect(_on_level_up)
	EventBus.settings_changed.connect(_on_settings_changed)
	EventBus.bumper_harvest_changed.connect(_on_bumper_harvest_changed)


## Plays a named SFX clip using the pooled AudioStreamPlayers.
func play_sfx(sfx_name: String, pitch_scale: float = 1.0) -> void:
	if _sfx_vol <= 0.001 or _sfx_pool.is_empty():
		return
	if not _sfx_cache.has(sfx_name):
		return
	var stream: AudioStream = _sfx_cache[sfx_name] as AudioStream
	if stream == null:
		return
	var player: AudioStreamPlayer = _sfx_pool[_sfx_index]
	_sfx_index = (_sfx_index + 1) % _sfx_pool.size()
	player.stream = stream
	player.pitch_scale = pitch_scale
	player.volume_db = linear_to_db(_sfx_vol)
	player.play()


## Triggers gentle handheld vibration on supported mobile devices when enabled.
func trigger_haptic(duration_ms: int = 40) -> void:
	if not _haptics_enabled:
		return
	if duration_ms <= 0:
		return
	Input.vibrate_handheld(duration_ms)


func _on_cast_started(_cast_quality: float) -> void:
	play_sfx("cast")
	trigger_haptic(25)


func _on_bite_triggered(_catch_info: Dictionary) -> void:
	play_sfx("bite")
	trigger_haptic(85)


func _on_fish_caught(result: Dictionary) -> void:
	var rarity: String = String(result.get("rarity", "common"))
	if rarity == "legendary":
		play_sfx("catch_legendary")
		trigger_haptic(140)
	else:
		play_sfx("catch_success")
		trigger_haptic(60)


func _on_fish_escaped(_reason: String, _bait_consumed: bool) -> void:
	play_sfx("escape")
	trigger_haptic(50)


func _on_coins_changed(new_coins: int) -> void:
	if new_coins > _last_coins:
		play_sfx("coin")
	_last_coins = new_coins


func _on_level_up(_new_level: int) -> void:
	play_sfx("level_up")
	trigger_haptic(100)


func _on_settings_changed(settings: Dictionary) -> void:
	_update_from_settings(settings)


func _on_bumper_harvest_changed(active: bool) -> void:
	set_bumper_harvest_music(active)
