class_name FishingScene
extends Control
## Main portrait fishing gameplay view with full state machine:
## IDLE -> CHARGING -> WAITING -> BITE -> FIGHTING -> RESULT.
## All Catch Bar & Fish fight physics run strictly in _physics_process(delta) (FR-FISH-015).
## Supports automatic pause/resume on app background/focus loss (FR-FISH-016).

signal sfx_requested(sfx_name: String, pitch_scale: float)

enum FishingState {
	IDLE,
	CHARGING,
	WAITING,
	BITE,
	FIGHTING,
	RESULT,
}

const AVATAR_DIR: String = "res://assets/art/avatars/"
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

const WEATHER_ACCENTS: Dictionary = {
	"sunny": Color(1.0, 0.86, 0.35, 1.0),
	"rainy": Color(0.49, 0.75, 0.96, 1.0),
	"stormy": Color(0.75, 0.62, 0.98, 1.0),
}

const BOBBER_REST_POS: Vector2 = Vector2(214.0, 290.0)
const ROD_TIP_POS: Vector2 = Vector2(138.0, 224.0)

var state: FishingState = FishingState.IDLE
var _is_holding: bool = false
var _is_fight_paused: bool = false
var _is_app_paused: bool = false
var _is_view_active: bool = true

# Charging state
var _charge_value: float = 0.0
var _charge_dir: float = 1.0
var _charge_speed: float = 1.25
var _last_cast_quality: float = 0.0

# Waiting & Bite state
var _wait_timer: float = 0.0
var _bite_timer: float = 0.0
var _active_bite_info: Dictionary = {}

# Fight physics state (updated strictly in _physics_process)
var _bar_pos: float = 0.0
var _bar_vel: float = 0.0
var _bar_height: float = 0.26
var _fish_pos: float = 0.35
var _fish_vel: float = 0.0
var _fish_target: float = 0.5
var _fish_ai_timer: float = 0.0
var _fight_progress: float = 0.35
var _fight_difficulty: float = 0.25
var _fight_pattern: String = "calm"
var _drain_reduction: float = 0.0
var _reel_tick_cooldown: float = 0.0
var _fish_overlapping: bool = false

# Visual timers
var _anim_time: float = 0.0
var _ripple_time: float = 10.0
var _status_timer: float = 0.0
var _storm_flash_timer: float = 0.0
var _current_weather: String = "sunny"
var _current_time_of_day: String = "morning"

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Cached physics tuning
var _phys_gravity: float = 1.35
var _phys_lift_accel: float = 2.40
var _phys_max_vel: float = 1.10
var _phys_bounce_damping: float = 0.35
var _phys_fill_rate: float = 0.30
var _phys_drain_rate: float = 0.18
var _phys_bar_base_height: float = 0.26
var _phys_start_progress: float = 0.35
var _phys_fish_base_speed: float = 0.22
var _phys_fish_max_speed: float = 0.85

# Node references
@onready var biome_bg: TextureRect = $WorldView/BiomeBg
@onready var time_tint: ColorRect = $WorldView/TimeTint
@onready var weather_particles: CPUParticles2D = $WorldView/WeatherParticles
@onready var storm_flash: ColorRect = $WorldView/StormFlash
@onready var fishing_line: Node2D = $WorldView/FishingLine
@onready var ripple_effect: Node2D = $WorldView/RippleEffect
@onready var avatar_container: Control = $WorldView/AvatarContainer
@onready var layer_base: TextureRect = $WorldView/AvatarContainer/LayerBase
@onready var layer_outfit: TextureRect = $WorldView/AvatarContainer/LayerOutfit
@onready var layer_accessory: TextureRect = $WorldView/AvatarContainer/LayerAccessory
@onready var layer_hat: TextureRect = $WorldView/AvatarContainer/LayerHat
@onready var bobber_sprite: TextureRect = $WorldView/BobberSprite
@onready var alert_bang: TextureRect = $WorldView/AlertBang

@onready var quick_equip_btn: Button = $TopOverlay/TopRow/QuickEquipPill/EquipRow/EquipBtn
@onready var biome_btn: Button = $TopOverlay/TopRow/BiomeBtn
@onready var pole_icon: TextureRect = $TopOverlay/TopRow/QuickEquipPill/EquipRow/PoleIcon
@onready var pole_label: Label = $TopOverlay/TopRow/QuickEquipPill/EquipRow/PoleLabel
@onready var bait_icon: TextureRect = $TopOverlay/TopRow/QuickEquipPill/EquipRow/BaitIcon
@onready var bait_label: Label = $TopOverlay/TopRow/QuickEquipPill/EquipRow/BaitLabel
@onready var status_banner: PanelContainer = $StatusBanner
@onready var status_label: Label = $StatusBanner/StatusLabel

@onready var cast_meter_panel: PanelContainer = $CastMeterPanel
@onready var cast_track: Control = $CastMeterPanel/CastTrack
@onready var sweet_spot_band: ColorRect = $CastMeterPanel/CastTrack/SweetSpotBand
@onready var cast_fill: ColorRect = $CastMeterPanel/CastTrack/CastFill
@onready var cast_marker: ColorRect = $CastMeterPanel/CastTrack/CastMarker

@onready var fight_gauge_panel: PanelContainer = $FightGaugePanel
@onready var water_track: Control = $FightGaugePanel/GaugeRow/WaterTrack
@onready var catch_bar: Panel = $FightGaugePanel/GaugeRow/WaterTrack/CatchBar
@onready var fish_icon: TextureRect = $FightGaugePanel/GaugeRow/WaterTrack/FishIcon
@onready var progress_track: Control = $FightGaugePanel/GaugeRow/ProgressTrack
@onready var progress_fill: ColorRect = $FightGaugePanel/GaugeRow/ProgressTrack/ProgressFill

@onready var lower_touch_zone: Control = $LowerTouchZone
@onready var action_hint_panel: PanelContainer = $LowerTouchZone/ActionHintPanel
@onready var action_hint_label: Label = $LowerTouchZone/ActionHintPanel/ActionHintLabel

@onready var pause_overlay: ColorRect = $PauseOverlay
@onready var resume_btn: Button = $PauseOverlay/PauseCard/PauseVBox/ResumeBtn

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

var _result_is_legendary: bool = false


func _ready() -> void:
	_rng.randomize()
	_load_physics_tuning()
	_setup_custom_draws()
	_connect_signals()
	refresh_all()
	_enter_state(FishingState.IDLE)


func _load_physics_tuning() -> void:
	if AppContainer.content_db == null:
		return
	var phys: Dictionary = AppContainer.content_db.get_tuning_dict("fight_physics")
	_phys_gravity = float(phys.get("gravity", _phys_gravity))
	_phys_lift_accel = float(phys.get("lift_accel", _phys_lift_accel))
	_phys_max_vel = float(phys.get("max_velocity", _phys_max_vel))
	_phys_bounce_damping = float(phys.get("bounce_damping", _phys_bounce_damping))
	_phys_fill_rate = float(phys.get("fill_rate", _phys_fill_rate))
	_phys_drain_rate = float(phys.get("drain_rate", _phys_drain_rate))
	_phys_bar_base_height = float(phys.get("bar_base_height", _phys_bar_base_height))
	_phys_start_progress = float(phys.get("start_progress", _phys_start_progress))
	_phys_fish_base_speed = float(phys.get("fish_base_speed", _phys_fish_base_speed))
	_phys_fish_max_speed = float(phys.get("fish_max_speed", _phys_fish_max_speed))


func _setup_custom_draws() -> void:
	fishing_line.draw.connect(_draw_fishing_line)
	ripple_effect.draw.connect(_draw_ripples)
	lower_touch_zone.gui_input.connect(_on_lower_touch_input)
	quick_equip_btn.pressed.connect(_on_quick_equip_pressed)
	biome_btn.pressed.connect(open_biome_selector)
	biome_close_btn.pressed.connect(_on_close_biome_modal)
	resume_btn.pressed.connect(_on_resume_pressed)
	result_dismiss_btn.pressed.connect(_on_result_dismiss_pressed)


func _connect_signals() -> void:
	EventBus.biome_changed.connect(_on_biome_changed)
	EventBus.loadout_changed.connect(_on_loadout_changed)
	EventBus.inventory_changed.connect(_on_inventory_changed)
	EventBus.world_time_changed.connect(_on_world_time_changed)


func _notification(what: int) -> void:
	# FR-FISH-016: Freeze fight physics, wait timer, and bite timer on app background/focus loss.
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_is_app_paused = true
			if state == FishingState.FIGHTING and not _is_fight_paused:
				_pause_fight()
			elif state == FishingState.CHARGING:
				_is_holding = false
				_enter_state(FishingState.IDLE)
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			_is_app_paused = false


## Called by Main when tab visibility switches.
func set_view_active(active: bool) -> void:
	_is_view_active = active
	if not active:
		_is_holding = false
		if state == FishingState.FIGHTING and not _is_fight_paused:
			_pause_fight()
		elif state == FishingState.CHARGING or state == FishingState.WAITING:
			_enter_state(FishingState.IDLE)
	else:
		refresh_all()


## Refreshes biome background, avatar layers, weather/time tint, and quick-equip pill.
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

	# Status feedback auto-hide
	if _status_timer > 0.0:
		_status_timer -= delta
		if _status_timer <= 0.0:
			status_banner.visible = false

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

	_update_visual_animations()

	# Non-fight state timers (frozen cleanly while app is backgrounded/unfocused)
	if not _is_app_paused:
		match state:
			FishingState.CHARGING:
				_update_charging_meter(delta)
			FishingState.WAITING:
				_wait_timer -= delta
				if _wait_timer <= 0.0:
					_trigger_bite()
			FishingState.BITE:
				_bite_timer -= delta
				if _bite_timer <= 0.0:
					_on_bite_missed()

	# Subtle golden pulse/sparkle glow for Legendary catch modal
	if state == FishingState.RESULT and _result_is_legendary:
		legendary_glow.color.a = 0.14 + 0.10 * sin(_anim_time * 5.0)
	else:
		legendary_glow.color.a = 0.0


func _physics_process(delta: float) -> void:
	# FR-FISH-015: ALL Catch Bar & Fish fight physics run at fixed physics tick.
	if state != FishingState.FIGHTING or _is_fight_paused or _is_app_paused or not _is_view_active:
		return

	# 1. Catch Bar lift & gravity physics
	if _is_holding:
		_bar_vel += _phys_lift_accel * delta
	else:
		_bar_vel -= _phys_gravity * delta

	_bar_vel = clampf(_bar_vel, -_phys_max_vel, _phys_max_vel)
	_bar_pos += _bar_vel * delta

	var max_bar_pos: float = maxf(0.0, 1.0 - _bar_height)
	if _bar_pos <= 0.0:
		_bar_pos = 0.0
		if _bar_vel < -0.18:
			_bar_vel = absf(_bar_vel) * _phys_bounce_damping
		else:
			_bar_vel = 0.0
	elif _bar_pos >= max_bar_pos:
		_bar_pos = max_bar_pos
		if _bar_vel > 0.0:
			_bar_vel = 0.0

	# 2. Fish AI movement physics
	_update_fish_movement(delta)

	# 3. Overlap check & progress update
	var overlap_pad: float = 0.03
	_fish_overlapping = (
		_fish_pos >= _bar_pos - overlap_pad
		and _fish_pos <= _bar_pos + _bar_height + overlap_pad
	)

	if _fish_overlapping:
		_fight_progress += _phys_fill_rate * delta
		_reel_tick_cooldown -= delta
		if _reel_tick_cooldown <= 0.0:
			_reel_tick_cooldown = 0.18
			sfx_requested.emit("reel_tick", _rng.randf_range(0.95, 1.12))
	else:
		var difficulty_drain_mult: float = 0.80 + _fight_difficulty * 0.45
		var effective_drain: float = _phys_drain_rate * (1.0 - _drain_reduction) * difficulty_drain_mult
		_fight_progress -= effective_drain * delta

	_fight_progress = clampf(_fight_progress, 0.0, 1.0)
	_update_fight_gauge_visuals()

	# 4. Win / loss checks
	if _fight_progress >= 1.0:
		_win_fight()
	elif _fight_progress <= 0.0:
		_lose_fight()


func _update_fish_movement(delta: float) -> void:
	_fish_ai_timer -= delta
	var max_speed: float = lerpf(_phys_fish_base_speed, _phys_fish_max_speed, _fight_difficulty)

	if _fish_ai_timer <= 0.0:
		match _fight_pattern:
			"calm":
				_fish_target = clampf(_fish_pos + _rng.randf_range(-0.24, 0.24), 0.10, 0.88)
				_fish_ai_timer = _rng.randf_range(1.0, 2.0)
			"steady":
				_fish_target = _rng.randf_range(0.12, 0.88)
				_fish_ai_timer = _rng.randf_range(0.75, 1.45)
			"darting":
				if _rng.randf() < 0.65:
					var jump_dir: float = -1.0 if _fish_pos > 0.5 else 1.0
					_fish_target = clampf(_fish_pos + jump_dir * _rng.randf_range(0.28, 0.55), 0.07, 0.93)
				else:
					_fish_target = _fish_pos
				_fish_ai_timer = _rng.randf_range(0.40, 1.05)
			"erratic":
				_fish_target = _rng.randf_range(0.06, 0.94)
				_fish_ai_timer = _rng.randf_range(0.24, 0.68)
			"sinker":
				if _rng.randf() < 0.30:
					_fish_target = _rng.randf_range(0.60, 0.92)
				else:
					_fish_target = _rng.randf_range(0.06, 0.34)
				_fish_ai_timer = _rng.randf_range(0.55, 1.25)
			_:
				_fish_target = _rng.randf_range(0.12, 0.88)
				_fish_ai_timer = _rng.randf_range(0.8, 1.5)

	var dist: float = _fish_target - _fish_pos
	var desired_vel: float = clampf(dist * 3.8, -max_speed, max_speed)
	var accel_rate: float = 5.5 if _fight_pattern == "erratic" or _fight_pattern == "darting" else 3.2
	_fish_vel = move_toward(_fish_vel, desired_vel, accel_rate * max_speed * delta + delta * 0.6)
	_fish_pos = clampf(_fish_pos + _fish_vel * delta, 0.06, 0.94)


func _update_charging_meter(delta: float) -> void:
	_charge_value += _charge_dir * _charge_speed * delta
	if _charge_value >= 1.0:
		_charge_value = 1.0
		_charge_dir = -1.0
	elif _charge_value <= 0.0:
		_charge_value = 0.0
		_charge_dir = 1.0
	_update_cast_meter_visuals()


func _update_cast_meter_visuals() -> void:
	var track_h: float = cast_track.size.y
	if track_h <= 1.0:
		track_h = 156.0
	var sweet_min: float = float(AppContainer.content_db.get_tuning_value("cast_quality_sweet_spot_min", 0.85))
	var sweet_max: float = float(AppContainer.content_db.get_tuning_value("cast_quality_sweet_spot_max", 0.95))

	var band_top: float = (1.0 - sweet_max) * track_h
	var band_h: float = maxf(6.0, (sweet_max - sweet_min) * track_h)
	sweet_spot_band.position = Vector2(0.0, band_top)
	sweet_spot_band.size = Vector2(cast_track.size.x, band_h)

	var fill_h: float = _charge_value * track_h
	cast_fill.position = Vector2(0.0, track_h - fill_h)
	cast_fill.size = Vector2(cast_track.size.x, fill_h)
	if _charge_value >= sweet_min and _charge_value <= sweet_max:
		cast_fill.color = Color(0.98, 0.84, 0.25, 1.0)
	else:
		cast_fill.color = Color(0.45, 0.78, 0.35, 1.0)

	cast_marker.position = Vector2(-3.0, clampf(track_h - fill_h - 3.0, 0.0, track_h - 6.0))
	cast_marker.size = Vector2(cast_track.size.x + 6.0, 6.0)


func _update_fight_gauge_visuals() -> void:
	var track_h: float = water_track.size.y
	var track_w: float = water_track.size.x
	if track_h <= 1.0:
		track_h = 220.0
	if track_w <= 1.0:
		track_w = 34.0

	var bar_px_h: float = _bar_height * track_h
	var bar_top_px: float = (1.0 - (_bar_pos + _bar_height)) * track_h
	catch_bar.position = Vector2(2.0, bar_top_px)
	catch_bar.size = Vector2(track_w - 4.0, bar_px_h)

	var bar_style: StyleBoxFlat = catch_bar.get_theme_stylebox("panel") as StyleBoxFlat
	if bar_style != null:
		if _fish_overlapping:
			bar_style.bg_color = Color(0.55, 0.88, 0.34, 0.92)
			bar_style.border_color = Color(1.0, 0.95, 0.55, 1.0)
		else:
			bar_style.bg_color = Color(0.40, 0.62, 0.28, 0.58)
			bar_style.border_color = Color(0.85, 0.68, 0.38, 0.9)

	var fish_y_px: float = (1.0 - _fish_pos) * track_h - fish_icon.size.y * 0.5
	fish_icon.position = Vector2((track_w - fish_icon.size.x) * 0.5, clampf(fish_y_px, 0.0, track_h - fish_icon.size.y))

	var prog_h: float = progress_track.size.y
	if prog_h <= 1.0:
		prog_h = 220.0
	var fill_h: float = _fight_progress * prog_h
	progress_fill.position = Vector2(0.0, prog_h - fill_h)
	progress_fill.size = Vector2(progress_track.size.x, fill_h)
	if _fight_progress < 0.30:
		progress_fill.color = Color(0.86, 0.28, 0.24, 1.0)
	elif _fight_progress < 0.65:
		progress_fill.color = Color(0.95, 0.78, 0.25, 1.0)
	else:
		progress_fill.color = Color(0.36, 0.82, 0.34, 1.0)


func _update_visual_animations() -> void:
	# Gentle avatar breathing & action tilt
	var breath_y: float = sin(_anim_time * 2.6) * 2.0
	match state:
		FishingState.IDLE:
			avatar_container.position = Vector2(56.0, 214.0 + breath_y)
			avatar_container.rotation = 0.0
		FishingState.CHARGING:
			avatar_container.position = Vector2(52.0, 214.0)
			avatar_container.rotation = -0.14 * _charge_value
		FishingState.WAITING:
			avatar_container.position = Vector2(56.0, 214.0 + breath_y * 0.6)
			avatar_container.rotation = 0.03
		FishingState.BITE:
			avatar_container.position = Vector2(56.0, 210.0)
			avatar_container.rotation = -0.08 + sin(_anim_time * 28.0) * 0.04
		FishingState.FIGHTING:
			var tug: float = sin(_anim_time * 18.0) * 2.5 if _fish_overlapping else 0.0
			avatar_container.position = Vector2(54.0, 212.0 + tug)
			avatar_container.rotation = -0.12 if _is_holding else -0.04
		FishingState.RESULT:
			avatar_container.position = Vector2(56.0, 214.0 + breath_y)
			avatar_container.rotation = 0.0

	# Bobber motion
	if bobber_sprite.visible:
		var bob_y: float = sin(_anim_time * 3.5) * 3.0
		if state == FishingState.BITE:
			bob_y = 6.0 + absf(sin(_anim_time * 18.0)) * 4.0
		elif state == FishingState.FIGHTING:
			bob_y = sin(_anim_time * 16.0) * 5.0
			bobber_sprite.position.x = BOBBER_REST_POS.x + sin(_anim_time * 7.0) * 14.0
		else:
			bobber_sprite.position.x = BOBBER_REST_POS.x
		bobber_sprite.position.y = BOBBER_REST_POS.y + bob_y

	# Alert '!' bounce
	if alert_bang.visible:
		var bounce: float = absf(sin(_anim_time * 11.0)) * 10.0
		alert_bang.position = Vector2(bobber_sprite.position.x, bobber_sprite.position.y - 44.0 - bounce)

	fishing_line.queue_redraw()
	ripple_effect.queue_redraw()


func _draw_fishing_line() -> void:
	if not bobber_sprite.visible:
		return
	var start_pt: Vector2 = ROD_TIP_POS + Vector2(0.0, avatar_container.position.y - 214.0)
	var end_pt: Vector2 = bobber_sprite.position + bobber_sprite.size * 0.5
	var mid_pt: Vector2 = (start_pt + end_pt) * 0.5
	if state == FishingState.WAITING:
		mid_pt.y += 18.0
	elif state == FishingState.FIGHTING:
		mid_pt.y += 3.0 if _is_holding else 14.0
	var line_col: Color = Color(0.95, 0.96, 1.0, 0.85)
	fishing_line.draw_line(start_pt, mid_pt, line_col, 1.5)
	fishing_line.draw_line(mid_pt, end_pt, line_col, 1.5)


func _draw_ripples() -> void:
	if not bobber_sprite.visible or _ripple_time > 2.2:
		return
	var center: Vector2 = bobber_sprite.position + Vector2(bobber_sprite.size.x * 0.5, bobber_sprite.size.y * 0.72)
	var alpha: float = clampf(1.0 - (_ripple_time / 2.2), 0.0, 0.8)
	var r1: float = 8.0 + _ripple_time * 18.0
	var r2: float = maxf(0.0, _ripple_time * 12.0 - 4.0)
	var col: Color = Color(0.92, 0.97, 1.0, alpha)
	ripple_effect.draw_arc(center, r1, 0.0, TAU, 24, col, 1.5)
	if r2 > 2.0:
		ripple_effect.draw_arc(center, r2, 0.0, TAU, 20, Color(0.92, 0.97, 1.0, alpha * 0.7), 1.0)


func _enter_state(new_state: FishingState) -> void:
	state = new_state
	_is_fight_paused = false
	pause_overlay.visible = false
	cast_meter_panel.visible = (state == FishingState.CHARGING)
	fight_gauge_panel.visible = (state == FishingState.FIGHTING)
	result_modal.visible = (state == FishingState.RESULT)
	bobber_sprite.visible = (state == FishingState.WAITING or state == FishingState.BITE or state == FishingState.FIGHTING)
	alert_bang.visible = (state == FishingState.BITE)

	match state:
		FishingState.IDLE:
			_is_holding = false
			action_hint_panel.visible = true
			action_hint_label.text = "HOLD TO CAST"
			_set_hint_accent(Color(0.365, 0.608, 0.278, 0.95))
		FishingState.CHARGING:
			_charge_value = 0.0
			_charge_dir = 1.0
			action_hint_panel.visible = true
			action_hint_label.text = "RELEASE IN GOLD!"
			_set_hint_accent(Color(0.831, 0.569, 0.169, 0.95))
			_update_cast_meter_visuals()
		FishingState.WAITING:
			action_hint_panel.visible = true
			action_hint_label.text = "WAIT FOR A BITE..."
			_set_hint_accent(Color(0.24, 0.45, 0.65, 0.90))
		FishingState.BITE:
			action_hint_panel.visible = true
			action_hint_label.text = "TAP NOW! HOOK IT!"
			_set_hint_accent(Color(0.85, 0.30, 0.22, 0.96))
		FishingState.FIGHTING:
			action_hint_panel.visible = true
			action_hint_label.text = "HOLD TO LIFT · RELEASE"
			_set_hint_accent(Color(0.365, 0.608, 0.278, 0.95))
			_update_fight_gauge_visuals()
		FishingState.RESULT:
			_is_holding = false
			action_hint_panel.visible = false


func _set_hint_accent(col: Color) -> void:
	var style: StyleBoxFlat = action_hint_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if style != null:
		style.bg_color = col


func _show_status(message: String, duration: float = 2.0) -> void:
	status_label.text = message
	status_banner.visible = true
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
	if _is_fight_paused:
		return
	match state:
		FishingState.IDLE:
			_is_holding = true
			_enter_state(FishingState.CHARGING)
		FishingState.WAITING:
			# Early pull cancels cleanly without losing bait
			_show_status("Cast cancelled", 1.1)
			_enter_state(FishingState.IDLE)
		FishingState.BITE:
			_start_fight()
		FishingState.FIGHTING:
			_is_holding = true


func _handle_release() -> void:
	if state == FishingState.CHARGING and _is_holding:
		_is_holding = false
		_finish_cast()
	else:
		_is_holding = false


func _finish_cast() -> void:
	_last_cast_quality = AppContainer.catch_resolver.compute_cast_quality(_charge_value)
	EventBus.cast_started.emit(_last_cast_quality)

	var lo: Dictionary = AppContainer.player_state.equipped_loadout
	var biome_id: String = String(lo.get("biome_id", "biome_pond"))
	var bait_id: String = String(lo.get("bait_id", ""))
	var bobber_id: String = String(lo.get("bobber_id", "bobber_cork"))
	_wait_timer = AppContainer.catch_resolver.compute_bite_wait_time(biome_id, bait_id, bobber_id)

	_ripple_time = 0.0
	sfx_requested.emit("splash", 1.0)
	if _last_cast_quality >= 0.99:
		_show_status("PERFECT CAST!", 1.4)
	elif _last_cast_quality >= 0.70:
		_show_status("Great cast!", 1.2)
	_enter_state(FishingState.WAITING)


func _trigger_bite() -> void:
	_active_bite_info = AppContainer.resolve_bite(_last_cast_quality)
	if _active_bite_info.is_empty():
		_show_status("Nothing bit...", 1.5)
		_enter_state(FishingState.IDLE)
		return
	_bite_timer = float(AppContainer.content_db.get_tuning_value("bite_reaction_window_sec", 2.0))
	_ripple_time = 0.0
	sfx_requested.emit("splash", 1.25)
	_enter_state(FishingState.BITE)


func _on_bite_missed() -> void:
	# FR-BAIT-003: Missing the bite keeps bait.
	AppContainer.miss_bite()
	_show_status("Too slow! Bait kept.", 2.2)
	_active_bite_info = {}
	_enter_state(FishingState.IDLE)


func _start_fight() -> void:
	EventBus.fight_started.emit(_active_bite_info)
	var bar_mult: float = float(_active_bite_info.get("catch_bar_size", 1.0))
	_bar_height = clampf(_phys_bar_base_height * bar_mult, 0.16, 0.56)
	_bar_pos = clampf(0.18, 0.0, 1.0 - _bar_height)
	_bar_vel = 0.0
	_fish_pos = 0.45
	_fish_vel = 0.0
	_fish_target = 0.55
	_fish_ai_timer = 0.35
	_fight_progress = _phys_start_progress
	_fight_difficulty = float(_active_bite_info.get("fight_difficulty", 0.25))
	_fight_pattern = String(_active_bite_info.get("movement_pattern", "calm"))
	_drain_reduction = float(_active_bite_info.get("drain_reduction", 0.0))
	_reel_tick_cooldown = 0.0
	_fish_overlapping = false
	_is_holding = false

	# Tint fight fish icon by rarity for instant visual excitement
	var rarity: String = String(_active_bite_info.get("rarity", "common"))
	var fish_tex: Texture2D = _load_texture(FISH_DIR + String(_active_bite_info.get("species_id", "")) + ".png")
	if fish_tex != null:
		fish_icon.texture = fish_tex
		fish_icon.modulate = Color(1, 1, 1, 1)
	else:
		fish_icon.texture = _load_texture(UI_DIR + "icon_fish.png")
		fish_icon.modulate = RARITY_COLORS.get(rarity, Color.WHITE)

	_enter_state(FishingState.FIGHTING)


func _win_fight() -> void:
	_is_holding = false
	var result: Dictionary = AppContainer.complete_catch(_active_bite_info)
	_active_bite_info = {}
	_populate_result_modal(result)
	_enter_state(FishingState.RESULT)


func _lose_fight() -> void:
	_is_holding = false
	# FR-BAIT-003: Escaping during a fight consumes bait.
	var fail_res: Dictionary = AppContainer.fail_fight()
	var bait_lost: bool = bool(fail_res.get("bait_consumed", false))
	_show_status("Fish escaped! Bait lost." if bait_lost else "Fish escaped!", 2.4)
	_active_bite_info = {}
	_enter_state(FishingState.IDLE)


func _pause_fight() -> void:
	_is_fight_paused = true
	_is_holding = false
	pause_overlay.visible = true


func _on_resume_pressed() -> void:
	sfx_requested.emit("ui_click", 1.0)
	_is_fight_paused = false
	pause_overlay.visible = false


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
	if state == FishingState.FIGHTING or state == FishingState.CHARGING:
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
	# Layer order: Base animal -> Outfit -> Accessories -> Hat
	if AppContainer.player_state == null:
		return
	var lo: Dictionary = AppContainer.player_state.equipped_loadout
	_apply_avatar_layer(layer_base, String(lo.get("animal_id", "animal_cat")))
	_apply_avatar_layer(layer_outfit, String(lo.get("outfit_id", "")))
	_apply_avatar_layer(layer_accessory, String(lo.get("accessory_id", "")))
	_apply_avatar_layer(layer_hat, String(lo.get("hat_id", "")))


func _apply_avatar_layer(rect: TextureRect, item_id: String) -> void:
	if item_id == "":
		rect.texture = null
		rect.visible = false
		return
	var tex: Texture2D = _load_texture(AVATAR_DIR + item_id + ".png")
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
	time_tint.color = TIME_TINTS.get(_current_time_of_day, Color(1, 1, 1, 0))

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


func _on_biome_changed(_biome_id: String) -> void:
	_refresh_biome()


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
