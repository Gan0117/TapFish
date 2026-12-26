class_name FishingScene
extends Control
## Top-down (俯视) pixel-sandbox fishing gameplay view (TapFish v0.6).
## State machine: WALKING_IN -> IDLE -> CHARGING -> CASTING -> WAITING -> BITE -> REELING_IN -> RESULT.
## Damped Casting Meter physics run strictly in _physics_process(delta) (FR-FISH-015).
## Pauses cleanly on app background/focus loss and resumes seamlessly (FR-FISH-016).

signal sfx_requested(sfx_name: String, pitch_scale: float)

enum FishingState {
	WALKING_IN,
	IDLE,
	CHARGING,
	CASTING,
	WAITING,
	BITE,
	REELING_IN,
	RESULT,
}

const AVATAR_TOPDOWN_DIR: String = "res://assets/art/avatars_topdown/"
const BIOME_DIR: String = "res://assets/art/biomes/"
const FISH_DIR: String = "res://assets/art/fish/"
const ITEM_DIR: String = "res://assets/art/items/"
const UI_DIR: String = "res://assets/art/ui/"

const RARITY_COLORS: Dictionary = {
	"common": Color(0.55, 0.50, 0.42, 1.0),
	"rare": Color(0.24, 0.53, 0.85, 1.0),
	"legendary": Color(0.88, 0.62, 0.14, 1.0),
}

const TIME_TINTS: Dictionary = {
	"morning": Color(1.0, 0.90, 0.72, 0.14),
	"day": Color(1.0, 1.0, 1.0, 0.0),
	"evening": Color(0.96, 0.54, 0.28, 0.26),
	"night": Color(0.08, 0.12, 0.34, 0.48),
}

# Top-down 360x640 coordinates (pier top edge y=392, clear casting lane x=125..235, y=85..385)
const AVATAR_REST_POS: Vector2 = Vector2(148.0, 344.0)
const AVATAR_WALK_START_POS: Vector2 = Vector2(148.0, 536.0)
const ROD_TIP_REST_WORLD: Vector2 = Vector2(192.0, 330.0)
const WALK_FRAME_INTERVAL: float = 0.28
const BREATH_PERIOD_SEC: float = 2.4
const CATCH_ANIM_DURATION: float = 0.65

const SHADOW_CONFIGS: Array[Dictionary] = [
	{"y": 118.0, "min_x": 122.0, "max_x": 214.0, "speed": 15.0, "dir": 1.0, "phase": 0.0},
	{"y": 196.0, "min_x": 120.0, "max_x": 216.0, "speed": 11.5, "dir": -1.0, "phase": 1.8},
	{"y": 274.0, "min_x": 126.0, "max_x": 218.0, "speed": 16.5, "dir": 1.0, "phase": 3.4},
]

var state: FishingState = FishingState.IDLE
var _is_holding: bool = false
var _is_app_paused: bool = false
var _is_view_active: bool = true

# Walk-in animation state
var _walk_timer: float = 0.0
var _walk_frame_timer: float = 0.0
var _walk_step_toggle: bool = false
var _current_pose: String = "idle"

# Charging meter physics state (updated strictly in _physics_process)
var _charge_value: float = 0.0
var _charge_vel: float = 0.0
var _charge_dir: float = 1.0
var _cast_power: float = 0.0
var _last_cast_quality: float = 0.0

# Casting arc state
var _cast_timer: float = 0.0
var _cast_start_pos: Vector2 = ROD_TIP_REST_WORLD
var _bobber_target_pos: Vector2 = Vector2(180.0, 180.0)

# Waiting, Bite & Reel-in state
var _wait_timer: float = 0.0
var _bite_timer: float = 0.0
var _active_bite_info: Dictionary = {}
var _reel_timer: float = 0.0
var _pending_result: Dictionary = {}
var _reel_start_pos: Vector2 = Vector2(180.0, 180.0)
var _reel_is_legendary: bool = false

# Ambient fish shadow state
var _shadows: Array[TextureRect] = []
var _shadow_dirs: Array[float] = []
var _shadow_base_y: Array[float] = []
var _bite_shadow_idx: int = -1

# Visual timers & atmosphere
var _anim_time: float = 0.0
var _ripple_time: float = 10.0
var _ambient_ripple_timer: float = 2.6
var _status_timer: float = 0.0
var _storm_flash_timer: float = 0.0
var _current_weather: String = "sunny"
var _current_time_of_day: String = "morning"
var _is_bumper_harvest: bool = false
var _bumper_harvest_minutes_left: float = 0.0
var _result_is_legendary: bool = false

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Cached cast physics tuning (from data/tuning.json cast_physics)
var _cast_damping: float = 2.10
var _charge_accel: float = 2.85
var _max_charge_vel: float = 1.05
var _bounce_damping: float = 0.25
var _walk_in_duration: float = 1.80
var _cast_throw_duration: float = 0.45

# Node references
@onready var biome_bg: TextureRect = $WorldView/BiomeBg
@onready var ambient_fish_layer: Control = $WorldView/AmbientFishLayer
@onready var time_tint: ColorRect = $WorldView/TimeTint
@onready var weather_particles: CPUParticles2D = $WorldView/WeatherParticles
@onready var storm_flash: ColorRect = $WorldView/StormFlash
@onready var ripple_effect: Node2D = $WorldView/RippleEffect
@onready var fishing_line: Node2D = $WorldView/FishingLine
@onready var bobber_sprite: TextureRect = $WorldView/BobberSprite
@onready var alert_bang: TextureRect = $WorldView/AlertBang
@onready var avatar_container: Control = $WorldView/AvatarContainer
@onready var rod_sprite: TextureRect = $WorldView/AvatarContainer/RodSprite
@onready var layer_base: TextureRect = $WorldView/AvatarContainer/LayerBase
@onready var layer_outfit: TextureRect = $WorldView/AvatarContainer/LayerOutfit
@onready var layer_accessory: TextureRect = $WorldView/AvatarContainer/LayerAccessory
@onready var layer_hat: TextureRect = $WorldView/AvatarContainer/LayerHat
@onready var caught_fish_sprite: TextureRect = $WorldView/CaughtFishSprite

@onready var lower_touch_zone: Control = $LowerTouchZone
@onready var action_hint_panel: PanelContainer = $ActionHintPanel
@onready var action_hint_label: Label = $ActionHintPanel/ActionHintLabel
@onready var quick_equip_btn: Button = $QuickEquipPill/EquipBtn
@onready var pole_icon: TextureRect = $QuickEquipPill/EquipRow/PoleIcon
@onready var pole_label: Label = $QuickEquipPill/EquipRow/PoleLabel
@onready var bait_icon: TextureRect = $QuickEquipPill/EquipRow/BaitIcon
@onready var bait_label: Label = $QuickEquipPill/EquipRow/BaitLabel
@onready var harvest_badge: PanelContainer = $HarvestBadge
@onready var harvest_label: Label = $HarvestBadge/HarvestLabel
@onready var status_banner: PanelContainer = $StatusBanner
@onready var status_label: Label = $StatusBanner/StatusLabel

@onready var cast_meter_panel: PanelContainer = $CastMeterPanel
@onready var cast_track: Control = $CastMeterPanel/CastTrack
@onready var sweet_spot_band: ColorRect = $CastMeterPanel/CastTrack/SweetSpotBand
@onready var cast_fill: ColorRect = $CastMeterPanel/CastTrack/CastFill
@onready var cast_marker: ColorRect = $CastMeterPanel/CastTrack/CastMarker

@onready var result_modal: ColorRect = $ResultModal
@onready var result_dismiss_btn: Button = $ResultModal/DismissBtn
@onready var result_card: PanelContainer = $ResultModal/ResultCard
@onready var legendary_banner: Label = $ResultModal/ResultCard/ResultVBox/LegendaryBanner
@onready var legendary_glow: ColorRect = $ResultModal/LegendaryGlow
@onready var badge_row: HBoxContainer = $ResultModal/ResultCard/ResultVBox/BadgeRow
@onready var result_fish_sprite: TextureRect = $ResultModal/ResultCard/ResultVBox/FishSpriteFrame/ResultFishSprite
@onready var result_name_label: Label = $ResultModal/ResultCard/ResultVBox/ResultNameLabel
@onready var result_rarity_pill: PanelContainer = $ResultModal/ResultCard/ResultVBox/MetaRow/RarityPill
@onready var result_rarity_label: Label = $ResultModal/ResultCard/ResultVBox/MetaRow/RarityPill/RarityLabel
@onready var result_size_label: Label = $ResultModal/ResultCard/ResultVBox/MetaRow/SizePill/SizeLabel
@onready var result_coins_label: Label = $ResultModal/ResultCard/ResultVBox/RewardRow/CoinsRewardLabel
@onready var result_xp_label: Label = $ResultModal/ResultCard/ResultVBox/RewardRow/XpRewardLabel

@onready var biome_modal: ColorRect = $BiomeModal
@onready var biome_list: VBoxContainer = $BiomeModal/BiomeCard/BiomeVBox/BiomeScroll/BiomeList
@onready var biome_close_btn: Button = $BiomeModal/BiomeCard/BiomeVBox/CloseBiomeBtn


func _ready() -> void:
	_rng.randomize()
	_load_cast_physics_tuning()
	_setup_shadows()
	_setup_custom_draws()
	_connect_signals()
	refresh_all()
	_enter_state(FishingState.IDLE)


func _load_cast_physics_tuning() -> void:
	if AppContainer.content_db == null:
		return
	var cfg: Dictionary = AppContainer.content_db.get_tuning_dict("cast_physics")
	_cast_damping = float(cfg.get("cast_damping", _cast_damping))
	_charge_accel = float(cfg.get("charge_accel", _charge_accel))
	_max_charge_vel = float(cfg.get("max_charge_vel", _max_charge_vel))
	_bounce_damping = float(cfg.get("bounce_damping", _bounce_damping))
	_walk_in_duration = float(cfg.get("walk_in_duration_sec", _walk_in_duration))
	_cast_throw_duration = float(cfg.get("cast_throw_duration_sec", _cast_throw_duration))


func _setup_shadows() -> void:
	_shadows.clear()
	_shadow_dirs.clear()
	_shadow_base_y.clear()
	for i: int in range(SHADOW_CONFIGS.size()):
		var node_name: String = "FishShadow%d" % i
		var s: TextureRect = ambient_fish_layer.get_node_or_null(node_name) as TextureRect
		if s == null:
			continue
		var cfg: Dictionary = SHADOW_CONFIGS[i]
		var dir_val: float = float(cfg.get("dir", 1.0))
		s.flip_h = (dir_val < 0.0)
		_shadows.append(s)
		_shadow_dirs.append(dir_val)
		_shadow_base_y.append(float(cfg.get("y", s.position.y)))


func _setup_custom_draws() -> void:
	fishing_line.draw.connect(_draw_fishing_line)
	ripple_effect.draw.connect(_draw_ripples)
	lower_touch_zone.gui_input.connect(_on_lower_touch_input)
	quick_equip_btn.pressed.connect(_on_quick_equip_pressed)
	biome_close_btn.pressed.connect(_on_close_biome_modal)
	result_dismiss_btn.pressed.connect(_on_result_dismiss_pressed)


func _connect_signals() -> void:
	EventBus.biome_changed.connect(_on_biome_changed)
	EventBus.loadout_changed.connect(_on_loadout_changed)
	EventBus.inventory_changed.connect(_on_inventory_changed)
	EventBus.world_time_changed.connect(_on_world_time_changed)
	EventBus.bumper_harvest_changed.connect(_on_bumper_harvest_changed)


func _notification(what: int) -> void:
	# FR-FISH-016: Pause WALKING_IN, CHARGING, CASTING, WAITING, and BITE cleanly on background/focus loss.
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_is_app_paused = true
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			_is_app_paused = false


## Called by Main when switching active route visibility.
func set_view_active(active: bool) -> void:
	_is_view_active = active
	if not active:
		_is_holding = false
		if state == FishingState.REELING_IN:
			caught_fish_sprite.visible = false
			caught_fish_sprite.rotation = 0.0
			caught_fish_sprite.scale = Vector2.ONE
			caught_fish_sprite.modulate = Color.WHITE
			_pending_result = {}
			_enter_state(FishingState.IDLE)
		elif state == FishingState.CHARGING or state == FishingState.CASTING or state == FishingState.WAITING:
			_enter_state(FishingState.IDLE)
	else:
		refresh_all()


## Plays the cozy walk-in animation from the lower wooden pier up to the fishing edge.
func play_walk_in() -> void:
	if state == FishingState.RESULT or state == FishingState.REELING_IN:
		return
	_is_holding = false
	_active_bite_info = {}
	_bite_shadow_idx = -1
	_walk_timer = 0.0
	_walk_frame_timer = 0.0
	_walk_step_toggle = false
	avatar_container.position = AVATAR_WALK_START_POS
	avatar_container.scale = Vector2.ONE
	avatar_container.rotation = 0.0
	_set_avatar_pose("walk_1")
	_enter_state(FishingState.WALKING_IN)


## Refreshes biome background, top-down avatar layers, weather/time tint, and quick-equip pill.
func refresh_all() -> void:
	_refresh_biome()
	_refresh_avatar()
	_refresh_equip_pill()
	if AppContainer.world_clock != null:
		_apply_world_atmosphere(AppContainer.get_world_snapshot())


func _process(delta: float) -> void:
	if not _is_view_active:
		return

	_anim_time += delta
	_ripple_time += delta

	# Status feedback auto-hide (restores ActionHintPanel when state uses it)
	if _status_timer > 0.0:
		_status_timer -= delta
		if _status_timer <= 0.0:
			status_banner.visible = false
			_restore_hint_visibility()

	# Subtle storm flash
	if _current_weather == "stormy":
		_storm_flash_timer -= delta
		if _storm_flash_timer <= 0.0:
			_storm_flash_timer = _rng.randf_range(5.0, 12.0)
			storm_flash.color = Color(0.92, 0.95, 1.0, 0.22)
		elif storm_flash.color.a > 0.0:
			storm_flash.color.a = maxf(0.0, storm_flash.color.a - delta * 1.4)
	else:
		storm_flash.color.a = 0.0

	# Active timers frozen cleanly while app is backgrounded/unfocused (FR-FISH-016)
	if not _is_app_paused:
		_update_ambient_shadows(delta)
		match state:
			FishingState.WALKING_IN:
				_update_walk_in(delta)
			FishingState.CASTING:
				_update_casting_arc(delta)
			FishingState.WAITING:
				_wait_timer -= delta
				_ambient_ripple_timer -= delta
				if _ambient_ripple_timer <= 0.0:
					_ambient_ripple_timer = _rng.randf_range(2.2, 3.2)
					_ripple_time = 0.0
				if _wait_timer <= 0.0:
					_trigger_bite()
			FishingState.BITE:
				_bite_timer -= delta
				if _bite_timer <= 0.0:
					_on_bite_missed()
			FishingState.REELING_IN:
				_update_reeling_in(delta)

	_update_visual_animations()

	# Subtle golden pulse glow for Legendary catch modal
	if state == FishingState.RESULT and _result_is_legendary:
		legendary_glow.color.a = 0.14 + 0.10 * sin(_anim_time * 5.0)
	else:
		legendary_glow.color.a = 0.0


func _physics_process(delta: float) -> void:
	# FR-FISH-015: Damped Casting Meter physics run strictly at fixed physics tick.
	if state != FishingState.CHARGING or _is_app_paused or not _is_view_active:
		return

	if _is_holding:
		_charge_vel += _charge_dir * _charge_accel * delta
		_charge_vel *= exp(-_cast_damping * delta)
		_charge_vel = clampf(_charge_vel, -_max_charge_vel, _max_charge_vel)
		_charge_value += _charge_vel * delta
		if _charge_value >= 1.0:
			_charge_value = 1.0
			_charge_dir = -1.0
			_charge_vel = -absf(_charge_vel) * _bounce_damping
		elif _charge_value <= 0.0:
			_charge_value = 0.0
			_charge_dir = 1.0
			_charge_vel = absf(_charge_vel) * _bounce_damping
		_update_cast_meter_visuals()


func _update_walk_in(delta: float) -> void:
	_walk_timer += delta
	_walk_frame_timer += delta
	if _walk_frame_timer >= WALK_FRAME_INTERVAL:
		_walk_frame_timer -= WALK_FRAME_INTERVAL
		_walk_step_toggle = not _walk_step_toggle
		_set_avatar_pose("walk_2" if _walk_step_toggle else "walk_1")

	var t: float = clampf(_walk_timer / maxf(0.1, _walk_in_duration), 0.0, 1.0)
	var ease_t: float = 1.0 - pow(1.0 - t, 2.0)
	var hop: float = -absf(sin(_walk_timer * PI / WALK_FRAME_INTERVAL)) * 2.5
	avatar_container.position = AVATAR_WALK_START_POS.lerp(AVATAR_REST_POS, ease_t) + Vector2(0.0, hop)
	avatar_container.scale = Vector2.ONE
	avatar_container.rotation = 0.0

	if t >= 1.0:
		avatar_container.position = AVATAR_REST_POS
		_set_avatar_pose("idle")
		_enter_state(FishingState.IDLE)


func _update_casting_arc(delta: float) -> void:
	_cast_timer += delta
	var t: float = clampf(_cast_timer / maxf(0.1, _cast_throw_duration), 0.0, 1.0)
	var ease_t: float = 1.0 - pow(1.0 - t, 2.0)

	var dist: float = _cast_start_pos.distance_to(_bobber_target_pos)
	var arc_height: float = clampf(dist * 0.24, 20.0, 52.0)
	var arc_x: float = sin(t * PI) * (-10.0 if _bobber_target_pos.x >= _cast_start_pos.x else 10.0)
	var cur_center: Vector2 = _cast_start_pos.lerp(_bobber_target_pos, ease_t)
	cur_center.y -= sin(t * PI) * arc_height
	cur_center.x += arc_x

	bobber_sprite.position = cur_center - bobber_sprite.size * 0.5
	var pop_scale: float = 1.0 + sin(t * PI) * 0.36
	bobber_sprite.scale = Vector2(pop_scale, pop_scale)

	# Forward rod swing
	rod_sprite.rotation = lerpf(0.50, -0.05, minf(1.0, t * 1.4)) if t < 0.72 else lerpf(-0.05, 0.08, (t - 0.72) / 0.28)

	if t >= 1.0:
		bobber_sprite.position = _bobber_target_pos - bobber_sprite.size * 0.5
		bobber_sprite.scale = Vector2.ONE
		_ripple_time = 0.0
		_ambient_ripple_timer = _rng.randf_range(2.2, 3.2)
		sfx_requested.emit("splash", 1.0)
		_set_avatar_pose("idle")

		_wait_timer = AppContainer.get_bite_wait_time()
		if _last_cast_quality >= 0.99:
			_show_status("PERFECT CAST!", 1.4)
		elif _last_cast_quality >= 0.70:
			_show_status("Great cast!", 1.2)
		_enter_state(FishingState.WAITING)


func _update_ambient_shadows(delta: float) -> void:
	for i: int in range(_shadows.size()):
		var s: TextureRect = _shadows[i]
		var cfg: Dictionary = SHADOW_CONFIGS[i]
		if state == FishingState.BITE and i == _bite_shadow_idx:
			var target_pos: Vector2 = _bobber_target_pos - s.size * 0.5 + Vector2(0.0, 2.0)
			var dx: float = target_pos.x - s.position.x
			if absf(dx) > 1.5:
				s.flip_h = (dx < 0.0)
			s.position = s.position.lerp(target_pos, minf(1.0, delta * 5.2))
			s.position.x += sin(_anim_time * 18.0) * 0.6
			s.modulate.a = 0.68
			continue

		var min_x: float = float(cfg.get("min_x", 122.0))
		var max_x: float = float(cfg.get("max_x", 216.0))
		var spd: float = float(cfg.get("speed", 14.0))
		var phase: float = float(cfg.get("phase", 0.0))
		var dir_val: float = _shadow_dirs[i]
		var nx: float = s.position.x + dir_val * spd * delta
		if nx >= max_x:
			nx = max_x
			dir_val = -1.0
		elif nx <= min_x:
			nx = min_x
			dir_val = 1.0
		_shadow_dirs[i] = dir_val
		s.flip_h = (dir_val < 0.0)
		s.position.x = nx
		s.position.y = _shadow_base_y[i] + sin(_anim_time * 1.15 + phase) * 3.0
		s.modulate.a = 0.44


func _update_cast_meter_visuals() -> void:
	var track_h: float = cast_track.size.y
	var track_w: float = cast_track.size.x
	if track_h <= 1.0:
		track_h = 112.0
	if track_w <= 1.0:
		track_w = 22.0

	var sweet_min: float = float(AppContainer.content_db.get_tuning_value("cast_quality_sweet_spot_min", 0.85))
	var sweet_max: float = float(AppContainer.content_db.get_tuning_value("cast_quality_sweet_spot_max", 0.95))

	var band_top: float = (1.0 - sweet_max) * track_h
	var band_h: float = maxf(6.0, (sweet_max - sweet_min) * track_h)
	sweet_spot_band.position = Vector2(0.0, band_top)
	sweet_spot_band.size = Vector2(track_w, band_h)

	var fill_h: float = _charge_value * track_h
	cast_fill.position = Vector2(0.0, track_h - fill_h)
	cast_fill.size = Vector2(track_w, fill_h)
	if _charge_value >= sweet_min and _charge_value <= sweet_max:
		cast_fill.color = Color(0.98, 0.84, 0.25, 1.0)
	else:
		cast_fill.color = Color(0.45, 0.78, 0.35, 1.0)

	cast_marker.position = Vector2(-3.0, clampf(track_h - fill_h - 3.0, 0.0, track_h - 6.0))
	cast_marker.size = Vector2(track_w + 6.0, 6.0)


func _update_visual_animations() -> void:
	var breath_wave: float = sin(_anim_time * TAU / BREATH_PERIOD_SEC)
	var breath_norm: float = breath_wave * 0.5 + 0.5

	match state:
		FishingState.WALKING_IN:
			rod_sprite.rotation = 0.24 + sin(_walk_timer * 7.0) * 0.06
		FishingState.IDLE:
			avatar_container.position = AVATAR_REST_POS + Vector2(0.0, -breath_norm * 1.6)
			avatar_container.scale = Vector2(1.0 - breath_norm * 0.01, 1.0 + breath_norm * 0.03)
			avatar_container.rotation = 0.0
			rod_sprite.rotation = 0.10 + breath_wave * 0.03
		FishingState.CHARGING:
			avatar_container.position = AVATAR_REST_POS + Vector2(0.0, _charge_value * 2.5)
			avatar_container.scale = Vector2(1.0 + _charge_value * 0.03, 1.0 - _charge_value * 0.04)
			avatar_container.rotation = 0.04 * _charge_value
			rod_sprite.rotation = 0.14 + _charge_value * 0.42
		FishingState.CASTING:
			avatar_container.position = AVATAR_REST_POS + Vector2(0.0, -2.0)
			avatar_container.scale = Vector2(1.0, 1.04)
			avatar_container.rotation = -0.02
		FishingState.WAITING:
			# Cozy noticeable breathing move while waiting for a bite
			avatar_container.position = AVATAR_REST_POS + Vector2(0.0, -breath_norm * 2.2)
			avatar_container.scale = Vector2(1.0 - breath_norm * 0.015, 1.0 + breath_norm * 0.045)
			avatar_container.rotation = 0.0
			rod_sprite.rotation = 0.06 + breath_wave * 0.05
		FishingState.BITE:
			avatar_container.position = AVATAR_REST_POS + Vector2(0.0, -2.5 + sin(_anim_time * 24.0) * 1.2)
			avatar_container.scale = Vector2(1.02, 1.05)
			avatar_container.rotation = sin(_anim_time * 22.0) * 0.025
			rod_sprite.rotation = sin(_anim_time * 32.0) * 0.16
			# Pulse hint label softly for unmistakable affordance
			var pulse: float = 0.96 + 0.06 * absf(sin(_anim_time * 9.0))
			action_hint_panel.pivot_offset = action_hint_panel.size * 0.5
			action_hint_panel.scale = Vector2(pulse, pulse)
		FishingState.REELING_IN:
			avatar_container.position = AVATAR_REST_POS + Vector2(0.0, 2.0)
			avatar_container.scale = Vector2(1.02, 0.98)
			avatar_container.rotation = -0.04
			rod_sprite.rotation = -0.22
		FishingState.RESULT:
			avatar_container.position = AVATAR_REST_POS + Vector2(0.0, -breath_norm * 1.6)
			avatar_container.scale = Vector2(1.0, 1.0 + breath_norm * 0.025)
			avatar_container.rotation = 0.0
			rod_sprite.rotation = 0.10

	if state != FishingState.BITE:
		action_hint_panel.scale = Vector2.ONE

	# Bobber motion in water
	if bobber_sprite.visible and state != FishingState.CASTING and state != FishingState.REELING_IN:
		var bob_y: float = sin(_anim_time * 3.2) * 2.0
		if state == FishingState.BITE:
			bob_y = 4.5 + absf(sin(_anim_time * 18.0)) * 3.0
		bobber_sprite.position = (_bobber_target_pos - bobber_sprite.size * 0.5) + Vector2(0.0, bob_y)
		bobber_sprite.scale = Vector2.ONE

	# Alert '!' bounce above bobber (clamped below TopHud)
	if alert_bang.visible:
		var bounce: float = absf(sin(_anim_time * 11.0)) * 9.0
		var bang_y: float = maxf(62.0, _bobber_target_pos.y - alert_bang.size.y - 10.0 - bounce)
		alert_bang.position = Vector2(
			_bobber_target_pos.x - alert_bang.size.x * 0.5,
			bang_y
		)

	fishing_line.queue_redraw()
	ripple_effect.queue_redraw()
	if _is_bumper_harvest:
		_update_time_tint()


func _get_rod_tip_world_pos() -> Vector2:
	var tip_local: Vector2 = Vector2(rod_sprite.size.x * 0.5, 2.0)
	var tip_global: Vector2 = rod_sprite.get_global_transform() * tip_local
	return fishing_line.to_local(tip_global)


func _draw_fishing_line() -> void:
	if not bobber_sprite.visible:
		return
	var start_pt: Vector2 = _get_rod_tip_world_pos()
	var end_pt: Vector2 = bobber_sprite.position + bobber_sprite.size * 0.5
	var mid_pt: Vector2 = (start_pt + end_pt) * 0.5
	if state == FishingState.WAITING:
		mid_pt.x += sin(_anim_time * 2.0) * 6.0
	elif state == FishingState.CASTING:
		mid_pt.y -= 14.0
	var line_col: Color = Color(0.95, 0.97, 1.0, 0.88)
	fishing_line.draw_line(start_pt, mid_pt, line_col, 1.4)
	fishing_line.draw_line(mid_pt, end_pt, line_col, 1.4)


func _draw_ripples() -> void:
	if not bobber_sprite.visible or state == FishingState.CASTING:
		return
	var max_ripple_time: float = 1.4 if state == FishingState.BITE else 2.2
	if _ripple_time > max_ripple_time:
		return
	var center: Vector2 = bobber_sprite.position + Vector2(bobber_sprite.size.x * 0.5, bobber_sprite.size.y * 0.62)
	var alpha: float = clampf(1.0 - (_ripple_time / max_ripple_time), 0.0, 0.85)
	var speed: float = 22.0 if state == FishingState.BITE else 13.0
	var r1: float = 6.0 + _ripple_time * speed
	var r2: float = maxf(0.0, _ripple_time * (speed * 0.72) - 3.0)
	var col: Color = Color(0.94, 0.98, 1.0, alpha)
	ripple_effect.draw_arc(center, r1, 0.0, TAU, 24, col, 1.5)
	if r2 > 2.0:
		ripple_effect.draw_arc(center, r2, 0.0, TAU, 20, Color(0.94, 0.98, 1.0, alpha * 0.7), 1.0)


func _enter_state(new_state: FishingState) -> void:
	state = new_state
	cast_meter_panel.visible = (state == FishingState.CHARGING)
	result_modal.visible = (state == FishingState.RESULT)
	caught_fish_sprite.visible = (state == FishingState.REELING_IN)
	bobber_sprite.visible = (
		state == FishingState.CASTING
		or state == FishingState.WAITING
		or state == FishingState.BITE
		or state == FishingState.REELING_IN
	)
	alert_bang.visible = (state == FishingState.BITE)

	match state:
		FishingState.WALKING_IN:
			_is_holding = false
			action_hint_panel.visible = false
		FishingState.IDLE:
			_is_holding = false
			_bite_shadow_idx = -1
			_set_avatar_pose("idle")
			action_hint_label.text = "HOLD ANYWHERE TO CAST"
			_set_hint_accent(Color(0.10, 0.07, 0.05, 0.38))
			action_hint_panel.visible = (_status_timer <= 0.0)
		FishingState.CHARGING:
			_charge_value = 0.0
			_charge_vel = 0.0
			_charge_dir = 1.0
			_set_avatar_pose("idle")
			action_hint_label.text = "RELEASE IN GOLD!"
			_set_hint_accent(Color(0.42, 0.28, 0.06, 0.44))
			action_hint_panel.visible = (_status_timer <= 0.0)
			_update_cast_meter_visuals()
		FishingState.CASTING:
			_set_avatar_pose("cast")
			action_hint_label.text = "CASTING..."
			_set_hint_accent(Color(0.10, 0.20, 0.32, 0.40))
			action_hint_panel.visible = (_status_timer <= 0.0)
		FishingState.WAITING:
			_set_avatar_pose("idle")
			action_hint_label.text = "WAIT FOR A BITE..."
			_set_hint_accent(Color(0.08, 0.16, 0.26, 0.38))
			action_hint_panel.visible = (_status_timer <= 0.0)
		FishingState.BITE:
			action_hint_label.text = "TAP ANYWHERE TO CATCH!"
			_set_hint_accent(Color(0.52, 0.12, 0.08, 0.52))
			action_hint_panel.visible = (_status_timer <= 0.0)
		FishingState.REELING_IN:
			_is_holding = false
			_bite_shadow_idx = -1
			_set_avatar_pose("cast")
			rod_sprite.rotation = -0.22
			action_hint_panel.visible = false
		FishingState.RESULT:
			_is_holding = false
			_bite_shadow_idx = -1
			action_hint_panel.visible = false


func _set_hint_accent(col: Color) -> void:
	var style: StyleBoxFlat = action_hint_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if style != null:
		col.a = clampf(col.a, 0.0, 0.55)
		style.bg_color = col


func _restore_hint_visibility() -> void:
	action_hint_panel.visible = (
		state == FishingState.IDLE
		or state == FishingState.CHARGING
		or state == FishingState.CASTING
		or state == FishingState.WAITING
		or state == FishingState.BITE
	)


func _show_status(message: String, duration: float = 2.0) -> void:
	status_label.text = message
	status_banner.visible = true
	action_hint_panel.visible = false
	_status_timer = duration


func _on_lower_touch_input(event: InputEvent) -> void:
	var pressed: bool = false
	var released: bool = false

	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		pressed = touch.pressed
		released = not touch.pressed
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		# Ignore emulated mouse events generated from touchscreens to prevent double triggers
		if DisplayServer.is_touchscreen_available() and mb.device == -1:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			pressed = mb.pressed
			released = not mb.pressed
	else:
		return

	if pressed:
		_handle_press()
	elif released:
		_handle_release()


func _handle_press() -> void:
	if _is_app_paused or biome_modal.visible:
		return
	match state:
		FishingState.IDLE:
			_is_holding = true
			_enter_state(FishingState.CHARGING)
		FishingState.WAITING:
			# Early tap cancels cleanly without losing bait
			_show_status("Cast cancelled", 1.1)
			_enter_state(FishingState.IDLE)
		FishingState.BITE:
			_catch_on_bite()


func _handle_release() -> void:
	if state == FishingState.CHARGING and _is_holding:
		_is_holding = false
		_finish_cast()
	else:
		_is_holding = false


func _finish_cast() -> void:
	_cast_power = clampf(_charge_value, 0.0, 1.0)
	_last_cast_quality = AppContainer.catch_resolver.compute_cast_quality(_cast_power)
	EventBus.cast_started.emit(_last_cast_quality)

	# Compute power-scaled bobber distance inside clear casting lane (x=132..228, y=104..306)
	var dist: float = AppContainer.get_cast_distance_px(_cast_power)
	var rod_tip_rest: Vector2 = ROD_TIP_REST_WORLD
	var min_y: float = 104.0
	var max_y: float = minf(306.0, rod_tip_rest.y - 44.0)
	var target_y: float = clampf(rod_tip_rest.y - dist, min_y, max_y)
	var target_x: float = clampf(rod_tip_rest.x + _rng.randf_range(-26.0, 18.0), 132.0, 228.0)

	_cast_start_pos = _get_rod_tip_world_pos()
	_bobber_target_pos = Vector2(target_x, target_y)
	_cast_timer = 0.0
	bobber_sprite.position = _cast_start_pos - bobber_sprite.size * 0.5
	bobber_sprite.scale = Vector2.ONE

	_enter_state(FishingState.CASTING)


func _trigger_bite() -> void:
	_active_bite_info = AppContainer.resolve_bite(_last_cast_quality)
	if _active_bite_info.is_empty():
		_show_status("Nothing bit...", 1.5)
		_enter_state(FishingState.IDLE)
		return
	_bite_timer = AppContainer.get_bite_reaction_window()
	_ripple_time = 0.0
	_select_nearest_shadow_for_bite()
	sfx_requested.emit("splash", 1.25)
	_enter_state(FishingState.BITE)


func _select_nearest_shadow_for_bite() -> void:
	_bite_shadow_idx = -1
	var best_dist: float = INF
	for i: int in range(_shadows.size()):
		var c: Vector2 = _shadows[i].position + _shadows[i].size * 0.5
		var d: float = c.distance_to(_bobber_target_pos)
		if d < best_dist:
			best_dist = d
			_bite_shadow_idx = i


func _catch_on_bite() -> void:
	var bite_info: Dictionary = _active_bite_info
	_active_bite_info = {}
	_bite_shadow_idx = -1
	if bite_info.is_empty():
		_enter_state(FishingState.IDLE)
		return
	var result: Dictionary = AppContainer.complete_catch(bite_info)
	if result.is_empty():
		_enter_state(FishingState.IDLE)
		return
	_pending_result = result
	var species_id: String = String(result.get("species_id", ""))
	_reel_is_legendary = (String(result.get("rarity", "common")) == "legendary")
	caught_fish_sprite.texture = _load_texture(FISH_DIR + species_id + ".png")
	_reel_start_pos = _bobber_target_pos
	_reel_timer = 0.0
	_ripple_time = 0.0
	caught_fish_sprite.position = _reel_start_pos - caught_fish_sprite.size * 0.5
	caught_fish_sprite.scale = Vector2(0.45, 0.45)
	caught_fish_sprite.rotation = 0.0
	caught_fish_sprite.modulate = Color(1.0, 0.94, 0.55, 1.0) if _reel_is_legendary else Color.WHITE
	sfx_requested.emit("splash", 1.35)
	_enter_state(FishingState.REELING_IN)


func _update_reeling_in(delta: float) -> void:
	_reel_timer += delta
	var t: float = clampf(_reel_timer / CATCH_ANIM_DURATION, 0.0, 1.0)
	var ease_out_t: float = 1.0 - pow(1.0 - t, 3.0)

	# Zip bobber back to rod tip over the first 0.25s, then hide
	if _reel_timer < 0.25:
		var bt: float = clampf(_reel_timer / 0.25, 0.0, 1.0)
		var b_center: Vector2 = _reel_start_pos.lerp(_get_rod_tip_world_pos(), bt)
		bobber_sprite.position = b_center - bobber_sprite.size * 0.5
		bobber_sprite.visible = true
	else:
		bobber_sprite.visible = false

	# Parabolic leap out of the water toward center display spot
	var target_pos: Vector2 = Vector2(180.0, 210.0)
	var arc_pos: Vector2 = _reel_start_pos.lerp(target_pos, t)
	arc_pos.y -= 72.0 * 4.0 * t * (1.0 - t)
	caught_fish_sprite.position = arc_pos - caught_fish_sprite.size * 0.5
	var s: float = lerpf(0.45, 1.45, ease_out_t)
	caught_fish_sprite.scale = Vector2(s, s)
	caught_fish_sprite.rotation = sin(t * 24.0) * 0.24
	if _reel_is_legendary:
		var pulse: float = 0.86 + 0.14 * sin(t * 24.0)
		caught_fish_sprite.modulate = Color(1.0, 0.94 * pulse + 0.06, 0.55 * pulse, 1.0)
	else:
		caught_fish_sprite.modulate = Color.WHITE

	if _reel_timer >= CATCH_ANIM_DURATION:
		_finish_reel_in()


func _finish_reel_in() -> void:
	caught_fish_sprite.visible = false
	caught_fish_sprite.rotation = 0.0
	caught_fish_sprite.scale = Vector2.ONE
	caught_fish_sprite.modulate = Color.WHITE
	var result: Dictionary = _pending_result
	_pending_result = {}
	_populate_result_modal(result)
	_enter_state(FishingState.RESULT)


func _on_bite_missed() -> void:
	# FR-BAIT-003: Missing the bite keeps bait safely.
	AppContainer.miss_bite()
	_show_status("The fish swam away!", 2.2)
	_active_bite_info = {}
	_bite_shadow_idx = -1
	_enter_state(FishingState.IDLE)


func _populate_result_modal(result: Dictionary) -> void:
	var species_id: String = String(result.get("species_id", ""))
	var species_name: String = String(result.get("species_name", species_id))
	var rarity: String = String(result.get("rarity", "common"))
	var size_str: String = String(result.get("size", "small"))
	var coin_val: int = int(result.get("coin_value", 0))
	var xp_val: int = int(result.get("xp_gained", 0))
	var is_new: bool = bool(result.get("is_new_species", false))
	var is_record: bool = bool(result.get("is_new_record", false))
	var is_daily: bool = bool(result.get("is_daily_bonus", false))

	_result_is_legendary = (rarity == "legendary")
	legendary_banner.visible = _result_is_legendary
	legendary_glow.visible = _result_is_legendary
	var card_sb: StyleBoxFlat = result_card.get_theme_stylebox("panel") as StyleBoxFlat
	if card_sb != null:
		if _result_is_legendary:
			card_sb.border_color = Color(0.95, 0.72, 0.12, 1.0)
			card_sb.border_width_left = 4
			card_sb.border_width_top = 4
			card_sb.border_width_right = 4
			card_sb.border_width_bottom = 6
			card_sb.bg_color = Color(1.0, 0.96, 0.80, 1.0)
		else:
			card_sb.border_color = Color(0.369, 0.227, 0.133, 1.0)
			card_sb.border_width_left = 2
			card_sb.border_width_top = 2
			card_sb.border_width_right = 2
			card_sb.border_width_bottom = 4
			card_sb.bg_color = Color(0.957, 0.894, 0.757, 1.0)

	result_fish_sprite.texture = _load_texture(FISH_DIR + species_id + ".png")
	result_name_label.text = species_name
	result_rarity_label.text = rarity.to_upper()
	var r_style: StyleBoxFlat = result_rarity_pill.get_theme_stylebox("panel") as StyleBoxFlat
	if r_style != null:
		r_style.bg_color = RARITY_COLORS.get(rarity, RARITY_COLORS["common"])
	result_size_label.text = size_str.capitalize()
	result_coins_label.text = "%d c" % coin_val
	result_xp_label.text = "+%d XP" % xp_val

	# Clear and rebuild badge pills
	for child: Node in badge_row.get_children():
		child.queue_free()
	if is_new:
		badge_row.add_child(_make_badge("NEW!", Color(0.92, 0.68, 0.14, 1.0)))
	if is_record and not is_new:
		badge_row.add_child(_make_badge("NEW RECORD!", Color(0.84, 0.34, 0.24, 1.0)))
	if is_daily:
		badge_row.add_child(_make_badge("2x DAILY!", Color(0.32, 0.66, 0.26, 1.0)))
	badge_row.visible = (badge_row.get_child_count() > 0)


func _make_badge(text_val: String, bg_color: Color) -> PanelContainer:
	var pill: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.border_color = Color(0.18, 0.11, 0.06, 1.0)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	sb.corner_radius_top_left = 3
	sb.corner_radius_top_right = 3
	sb.corner_radius_bottom_left = 3
	sb.corner_radius_bottom_right = 3
	sb.anti_aliasing = false
	pill.add_theme_stylebox_override("panel", sb)

	var lbl: Label = Label.new()
	lbl.text = text_val
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.98, 0.90, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.18, 0.10, 0.05, 1.0))
	lbl.add_theme_constant_override("outline_size", 2)
	pill.add_child(lbl)
	return pill


func _on_result_dismiss_pressed() -> void:
	sfx_requested.emit("ui_click", 1.0)
	_result_is_legendary = false
	_enter_state(FishingState.IDLE)


func _on_quick_equip_pressed() -> void:
	sfx_requested.emit("ui_click", 1.0)
	EventBus.navigate_requested.emit("market_buy")


## Opens the Biome Selector modal (FR-BIOME-001..002).
func open_biome_selector() -> void:
	if state == FishingState.CHARGING or state == FishingState.CASTING or state == FishingState.REELING_IN:
		return
	sfx_requested.emit("ui_click", 1.0)
	_rebuild_biome_modal()
	biome_modal.visible = true


func _on_close_biome_modal() -> void:
	sfx_requested.emit("ui_click", 0.95)
	biome_modal.visible = false


func _rebuild_biome_modal() -> void:
	if AppContainer.content_db == null or AppContainer.player_state == null:
		return
	for child: Node in biome_list.get_children():
		child.queue_free()

	var ps: PlayerState = AppContainer.player_state
	var current_biome_id: String = String(ps.equipped_loadout.get("biome_id", "biome_pond"))

	for b: Dictionary in AppContainer.content_db.get_all_biomes():
		var b_id: String = String(b.get("id", ""))
		var b_name: String = String(b.get("name", b_id))
		var b_desc: String = String(b.get("description", ""))
		var req_lvl: int = int(b.get("unlock_level", 1))
		var cost: int = int(b.get("unlock_coins", 0))
		var unlocked: bool = ps.has_item("biome", b_id)
		var active: bool = (current_biome_id == b_id)

		var card: PanelContainer = PanelContainer.new()
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.content_margin_left = 8.0
		sb.content_margin_right = 8.0
		sb.content_margin_top = 8.0
		sb.content_margin_bottom = 8.0
		sb.bg_color = Color(0.99, 0.95, 0.82, 1.0) if active else Color(0.94, 0.88, 0.74, 1.0)
		sb.border_width_left = 2
		sb.border_width_top = 2
		sb.border_width_right = 2
		sb.border_width_bottom = 3
		sb.border_color = Color(0.88, 0.62, 0.16, 1.0) if active else Color(0.45, 0.28, 0.16, 1.0)
		sb.corner_radius_top_left = 4
		sb.corner_radius_top_right = 4
		sb.corner_radius_bottom_left = 4
		sb.corner_radius_bottom_right = 4
		sb.anti_aliasing = false
		card.add_theme_stylebox_override("panel", sb)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var preview: TextureRect = TextureRect.new()
		preview.texture = _load_texture(BIOME_DIR + b_id + ".png")
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		preview.custom_minimum_size = Vector2(46, 54)
		row.add_child(preview)

		var info_v: VBoxContainer = VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 2)
		row.add_child(info_v)

		var title_lbl: Label = Label.new()
		title_lbl.text = b_name
		title_lbl.add_theme_font_size_override("font_size", 13)
		title_lbl.add_theme_color_override("font_color", Color(0.18, 0.11, 0.06, 1.0))
		info_v.add_child(title_lbl)

		var desc_lbl: Label = Label.new()
		desc_lbl.text = b_desc
		desc_lbl.add_theme_font_size_override("font_size", 11)
		desc_lbl.add_theme_color_override("font_color", Color(0.36, 0.25, 0.16, 1.0))
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_v.add_child(desc_lbl)

		var act_btn: Button = Button.new()
		act_btn.custom_minimum_size = Vector2(78, 46)
		act_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		act_btn.add_theme_font_size_override("font_size", 11)
		if active:
			act_btn.text = "Here"
			act_btn.disabled = true
		elif unlocked:
			act_btn.text = "Travel"
			act_btn.theme_type_variation = &"PrimaryButton"
			act_btn.pressed.connect(func() -> void:
				sfx_requested.emit("ui_click", 1.05)
				AppContainer.select_biome(b_id)
				biome_modal.visible = false
				EventBus.toast_requested.emit("Traveled to %s!" % b_name, "info")
			)
		elif ps.level < req_lvl:
			act_btn.text = "Lv %d" % req_lvl
			act_btn.disabled = true
		else:
			act_btn.text = "Unlock\n%dc" % cost
			act_btn.disabled = (ps.coins < cost)
			act_btn.theme_type_variation = &"PrimaryButton"
			act_btn.pressed.connect(func() -> void:
				sfx_requested.emit("ui_click", 1.05)
				var res: Dictionary = AppContainer.unlock_biome(b_id)
				if bool(res.get("ok", false)):
					AppContainer.select_biome(b_id)
					biome_modal.visible = false
					EventBus.toast_requested.emit("Unlocked %s!" % b_name, "achievement")
				else:
					EventBus.toast_requested.emit("Cannot unlock yet", "warn")
			)
		row.add_child(act_btn)
		biome_list.add_child(card)


func _refresh_biome() -> void:
	if AppContainer.player_state == null:
		return
	var biome_id: String = String(AppContainer.player_state.equipped_loadout.get("biome_id", "biome_pond"))
	biome_bg.texture = _load_texture(BIOME_DIR + biome_id + ".png")


func _refresh_avatar() -> void:
	# Top-down layer order: Base -> Outfit -> Accessory -> Hat
	if AppContainer.player_state == null:
		return
	var lo: Dictionary = AppContainer.player_state.equipped_loadout
	_apply_avatar_base(String(lo.get("animal_id", "animal_cat")), _current_pose)
	_apply_cosmetic_layer(layer_outfit, String(lo.get("outfit_id", "")))
	_apply_cosmetic_layer(layer_accessory, String(lo.get("accessory_id", "")))
	_apply_cosmetic_layer(layer_hat, String(lo.get("hat_id", "")))


func _set_avatar_pose(pose: String) -> void:
	_current_pose = pose
	if AppContainer.player_state == null:
		return
	var animal_id: String = String(AppContainer.player_state.equipped_loadout.get("animal_id", "animal_cat"))
	_apply_avatar_base(animal_id, pose)


func _apply_avatar_base(animal_id: String, pose: String) -> void:
	var path: String = "%s%s_%s.png" % [AVATAR_TOPDOWN_DIR, animal_id, pose]
	var tex: Texture2D = _load_texture(path)
	if tex == null:
		tex = _load_texture("%s%s_idle.png" % [AVATAR_TOPDOWN_DIR, animal_id])
	layer_base.texture = tex
	layer_base.visible = (tex != null)


func _apply_cosmetic_layer(rect: TextureRect, item_id: String) -> void:
	if item_id == "":
		rect.texture = null
		rect.visible = false
		return
	var tex: Texture2D = _load_texture(AVATAR_TOPDOWN_DIR + item_id + ".png")
	rect.texture = tex
	rect.visible = (tex != null)


func _refresh_equip_pill() -> void:
	if AppContainer.player_state == null or AppContainer.content_db == null:
		return
	var lo: Dictionary = AppContainer.player_state.equipped_loadout
	var pole_id: String = String(lo.get("pole_id", "pole_wooden"))
	var pole_def: Dictionary = AppContainer.content_db.get_pole(pole_id)
	pole_icon.texture = _load_texture(ITEM_DIR + pole_id + ".png")
	pole_label.text = String(pole_def.get("name", "Pole")).replace(" Pole", "").replace("Master ", "")

	var bait_id: String = String(lo.get("bait_id", ""))
	if bait_id == "":
		bait_icon.texture = null
		bait_icon.visible = false
		bait_label.text = "No Bait"
	else:
		var qty: int = AppContainer.player_state.get_item_quantity("bait", bait_id)
		var bait_def: Dictionary = AppContainer.content_db.get_bait(bait_id)
		bait_icon.texture = _load_texture(ITEM_DIR + bait_id + ".png")
		bait_icon.visible = (bait_icon.texture != null)
		var short_name: String = String(bait_def.get("name", "Bait")).split(" ")[-1]
		bait_label.text = "%s ×%d" % [short_name, qty]


func _apply_world_atmosphere(snapshot: Dictionary) -> void:
	_current_time_of_day = String(snapshot.get("time_of_day", "day"))
	_current_weather = String(snapshot.get("weather", "sunny"))
	_is_bumper_harvest = bool(snapshot.get("bumper_harvest", AppContainer.is_bumper_harvest()))
	_bumper_harvest_minutes_left = float(snapshot.get("bumper_harvest_minutes_left", 0.0))
	_update_time_tint()
	_update_harvest_badge()

	if _current_weather == "rainy":
		weather_particles.emitting = true
		weather_particles.amount = 36
		weather_particles.initial_velocity_min = 190.0
		weather_particles.initial_velocity_max = 260.0
		weather_particles.color = Color(0.75, 0.88, 1.0, 0.55)
	elif _current_weather == "stormy":
		weather_particles.emitting = true
		weather_particles.amount = 70
		weather_particles.initial_velocity_min = 270.0
		weather_particles.initial_velocity_max = 360.0
		weather_particles.color = Color(0.82, 0.86, 1.0, 0.72)
	else:
		weather_particles.emitting = false


func _update_time_tint() -> void:
	var base_tint: Color = TIME_TINTS.get(_current_time_of_day, Color(1.0, 1.0, 1.0, 0.0))
	if not _is_bumper_harvest:
		time_tint.color = base_tint
		return
	var shimmer: float = 0.5 + 0.5 * sin(_anim_time * 2.8)
	var gold: Color = Color(1.0, 0.84, 0.30, 0.10 + 0.06 * shimmer)
	var out_a: float = clampf(base_tint.a + gold.a * (1.0 - base_tint.a), 0.0, 0.58)
	if out_a <= 0.001:
		time_tint.color = Color(1.0, 1.0, 1.0, 0.0)
	else:
		var mix_t: float = clampf(gold.a / out_a, 0.0, 0.65)
		time_tint.color = Color(
			lerpf(base_tint.r, gold.r, mix_t),
			lerpf(base_tint.g, gold.g, mix_t),
			lerpf(base_tint.b, gold.b, mix_t),
			out_a
		)


func _update_harvest_badge() -> void:
	harvest_badge.visible = _is_bumper_harvest
	if _is_bumper_harvest:
		var mins: int = maxi(1, int(ceil(_bumper_harvest_minutes_left)))
		harvest_label.text = "★ Harvest %dm" % mins


func _on_bumper_harvest_changed(active: bool) -> void:
	_is_bumper_harvest = active
	if AppContainer.world_clock != null:
		var snap: Dictionary = AppContainer.get_world_snapshot()
		_bumper_harvest_minutes_left = float(snap.get("bumper_harvest_minutes_left", 0.0))
	_update_harvest_badge()
	_update_time_tint()


func _on_biome_changed(_biome_id: String) -> void:
	_refresh_biome()
	if _is_view_active:
		play_walk_in()


func _on_loadout_changed(_slot_key: String, _item_id: String) -> void:
	_refresh_avatar()
	_refresh_equip_pill()


func _on_inventory_changed() -> void:
	_refresh_equip_pill()


func _on_world_time_changed(snapshot: Dictionary) -> void:
	_apply_world_atmosphere(snapshot)


func _load_texture(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
