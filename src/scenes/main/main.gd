class_name MainScene
extends Control
## Root TapFish portrait shell (360x640).
## Hosts Top HUD, Center Content Stack (Fishing / Market / Fishdex / Wardrobe / Community / Settings),
## Bottom Navigation Bar, AudioManager, Toast overlay, AgeGateOverlay, and OnboardingOverlay.

const WEATHER_COLORS: Dictionary = {
	"sunny": Color(1.0, 0.88, 0.42, 1.0),
	"rainy": Color(0.55, 0.78, 0.98, 1.0),
	"stormy": Color(0.80, 0.66, 1.0, 1.0),
}

const TOAST_ACCENTS: Dictionary = {
	"info": Color(0.32, 0.56, 0.78, 0.96),
	"coin": Color(0.82, 0.58, 0.14, 0.96),
	"warn": Color(0.80, 0.34, 0.24, 0.96),
	"achievement": Color(0.68, 0.48, 0.10, 0.98),
}

var _current_route: String = "fishing"
var _toast_timer: float = 0.0
var _toast_queue: Array[Dictionary] = []

@onready var audio_manager: AudioManager = $AudioManager
@onready var safe_area: MarginContainer = $SafeArea

# Top HUD
@onready var coins_label: Label = $SafeArea/RootLayout/TopHud/HudVBox/RowTop/CoinPill/CoinRow/CoinsLabel
@onready var level_label: Label = $SafeArea/RootLayout/TopHud/HudVBox/RowTop/LevelBox/LevelLabel
@onready var xp_bar: ProgressBar = $SafeArea/RootLayout/TopHud/HudVBox/RowTop/LevelBox/XpBar
@onready var biome_pill_btn: Button = $SafeArea/RootLayout/TopHud/HudVBox/RowTop/BiomePillBtn
@onready var time_label: Label = $SafeArea/RootLayout/TopHud/HudVBox/RowBottom/TimeLabel
@onready var weather_label: Label = $SafeArea/RootLayout/TopHud/HudVBox/RowBottom/WeatherLabel

# Content stack
@onready var fishing_scene: FishingScene = $SafeArea/RootLayout/ContentArea/FishingScene
@onready var market_scene: MarketScene = $SafeArea/RootLayout/ContentArea/MarketScene
@onready var fishdex_scene: FishdexScene = $SafeArea/RootLayout/ContentArea/FishdexScene
@onready var wardrobe_scene: WardrobeScene = $SafeArea/RootLayout/ContentArea/WardrobeScene
@onready var community_scene: CommunityScene = $SafeArea/RootLayout/ContentArea/CommunityScene
@onready var settings_scene: SettingsScene = $SafeArea/RootLayout/ContentArea/SettingsScene

# Bottom nav (6 views)
@onready var fish_nav_btn: Button = $SafeArea/RootLayout/BottomNav/NavRow/FishNavBtn
@onready var market_nav_btn: Button = $SafeArea/RootLayout/BottomNav/NavRow/MarketNavBtn
@onready var fishdex_nav_btn: Button = $SafeArea/RootLayout/BottomNav/NavRow/FishdexNavBtn
@onready var wardrobe_nav_btn: Button = $SafeArea/RootLayout/BottomNav/NavRow/WardrobeNavBtn
@onready var community_nav_btn: Button = $SafeArea/RootLayout/BottomNav/NavRow/CommunityNavBtn
@onready var settings_nav_btn: Button = $SafeArea/RootLayout/BottomNav/NavRow/SettingsNavBtn

# Overlays
@onready var toast_panel: PanelContainer = $ToastLayer/ToastPanel
@onready var toast_icon: TextureRect = $ToastLayer/ToastPanel/ToastRow/ToastIcon
@onready var toast_label: Label = $ToastLayer/ToastPanel/ToastRow/ToastLabel
@onready var age_gate_overlay: AgeGateOverlay = $AgeGateOverlay
@onready var onboarding_overlay: OnboardingOverlay = $OnboardingOverlay


func _ready() -> void:
	_apply_safe_area_insets()
	_connect_signals()
	_refresh_hud_from_state()
	navigate_to("fishing")
	_check_startup_gates()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_panel.visible = false
			_show_next_toast()


func _apply_safe_area_insets() -> void:
	if not OS.has_feature("mobile"):
		return
	var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
	var win_size: Vector2i = DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0:
		return
	var vp_size: Vector2 = get_viewport_rect().size
	var scale_x: float = vp_size.x / float(win_size.x)
	var scale_y: float = vp_size.y / float(win_size.y)
	var left_in: int = maxi(0, int(round(float(safe_rect.position.x) * scale_x)))
	var top_in: int = maxi(0, int(round(float(safe_rect.position.y) * scale_y)))
	var right_in: int = maxi(0, int(round(float(win_size.x - safe_rect.end.x) * scale_x)))
	var bottom_in: int = maxi(0, int(round(float(win_size.y - safe_rect.end.y) * scale_y)))
	safe_area.add_theme_constant_override("margin_left", left_in)
	safe_area.add_theme_constant_override("margin_top", top_in)
	safe_area.add_theme_constant_override("margin_right", right_in)
	safe_area.add_theme_constant_override("margin_bottom", bottom_in)


func _connect_signals() -> void:
	biome_pill_btn.pressed.connect(func() -> void:
		audio_manager.play_sfx("ui_click")
		if _current_route != "fishing":
			navigate_to("fishing")
		fishing_scene.open_biome_selector()
	)
	fish_nav_btn.pressed.connect(func() -> void:
		audio_manager.play_sfx("ui_click")
		navigate_to("fishing")
	)
	market_nav_btn.pressed.connect(func() -> void:
		audio_manager.play_sfx("ui_click")
		navigate_to("market")
	)
	fishdex_nav_btn.pressed.connect(func() -> void:
		audio_manager.play_sfx("ui_click")
		navigate_to("fishdex")
	)
	wardrobe_nav_btn.pressed.connect(func() -> void:
		audio_manager.play_sfx("ui_click")
		navigate_to("wardrobe")
	)
	community_nav_btn.pressed.connect(func() -> void:
		audio_manager.play_sfx("ui_click")
		navigate_to("community")
	)
	settings_nav_btn.pressed.connect(func() -> void:
		audio_manager.play_sfx("ui_click")
		navigate_to("settings")
	)

	fishing_scene.sfx_requested.connect(audio_manager.play_sfx)
	market_scene.sfx_requested.connect(audio_manager.play_sfx)
	fishdex_scene.sfx_requested.connect(audio_manager.play_sfx)
	wardrobe_scene.sfx_requested.connect(audio_manager.play_sfx)
	community_scene.sfx_requested.connect(audio_manager.play_sfx)
	settings_scene.sfx_requested.connect(audio_manager.play_sfx)
	onboarding_overlay.sfx_requested.connect(audio_manager.play_sfx)

	settings_scene.replay_tutorial_requested.connect(func() -> void:
		AppContainer.set_active_simulation(false)
		onboarding_overlay.open_tutorial_only()
	)

	age_gate_overlay.gate_passed.connect(_on_age_gate_passed)
	onboarding_overlay.onboarding_finished.connect(_on_onboarding_finished)

	EventBus.coins_changed.connect(_on_coins_changed)
	EventBus.xp_changed.connect(_on_xp_changed)
	EventBus.level_up.connect(_on_level_up)
	EventBus.world_time_changed.connect(_on_world_time_changed)
	EventBus.biome_changed.connect(_on_biome_changed)
	EventBus.toast_requested.connect(_on_toast_requested)
	EventBus.achievement_unlocked.connect(_on_achievement_unlocked)
	EventBus.navigate_requested.connect(navigate_to)


func _check_startup_gates() -> void:
	if AppContainer.player_state == null:
		return
	var ps: PlayerState = AppContainer.player_state
	if ps.under_13_blocked:
		AppContainer.set_active_simulation(false)
		age_gate_overlay.open_for_state(true)
		return
	if not ps.age_verified:
		AppContainer.set_active_simulation(false)
		age_gate_overlay.open_for_state(false)
		return
	_proceed_to_onboarding_or_play()


func _on_age_gate_passed() -> void:
	audio_manager.play_sfx("ui_click")
	_proceed_to_onboarding_or_play()


func _proceed_to_onboarding_or_play() -> void:
	var ps: PlayerState = AppContainer.player_state
	var need_starter: bool = not ps.starter_selected
	var need_tutorial: bool = not ps.tutorial_completed
	if need_starter or need_tutorial:
		AppContainer.set_active_simulation(false)
		onboarding_overlay.open_flow(need_starter, need_tutorial)
	else:
		AppContainer.set_active_simulation(true)


func _on_onboarding_finished() -> void:
	AppContainer.set_active_simulation(true)
	fishing_scene.refresh_all()


## Switches the center view stack between active routes.
func navigate_to(route: String) -> void:
	var normalized: String = route.to_lower()
	match normalized:
		"fishing":
			_current_route = "fishing"
		"market", "market_sell":
			_current_route = "market"
			market_scene.open_tab("sell")
		"market_buy":
			_current_route = "market"
			market_scene.open_tab("buy")
		"fishdex":
			_current_route = "fishdex"
		"wardrobe":
			_current_route = "wardrobe"
		"achievements", "badges":
			_current_route = "wardrobe"
			wardrobe_scene.open_tab("badges")
		"community":
			_current_route = "community"
		"settings":
			_current_route = "settings"
		_:
			_current_route = "fishing"

	var show_fish: bool = (_current_route == "fishing")
	var show_market: bool = (_current_route == "market")
	var show_dex: bool = (_current_route == "fishdex")
	var show_wardrobe: bool = (_current_route == "wardrobe")
	var show_community: bool = (_current_route == "community")
	var show_settings: bool = (_current_route == "settings")

	fishing_scene.visible = show_fish
	market_scene.visible = show_market
	fishdex_scene.visible = show_dex
	wardrobe_scene.visible = show_wardrobe
	community_scene.visible = show_community
	settings_scene.visible = show_settings

	fishing_scene.set_view_active(show_fish)
	if show_market:
		market_scene.refresh()
	if show_dex:
		fishdex_scene.refresh()
	if show_wardrobe:
		wardrobe_scene.refresh()
	if show_community:
		community_scene.refresh()
	if show_settings:
		settings_scene.refresh()

	var nav_pairs: Array = [
		[fish_nav_btn, show_fish],
		[market_nav_btn, show_market],
		[fishdex_nav_btn, show_dex],
		[wardrobe_nav_btn, show_wardrobe],
		[community_nav_btn, show_community],
		[settings_nav_btn, show_settings],
	]
	for p: Array in nav_pairs:
		var btn: Button = p[0] as Button
		var active: bool = bool(p[1])
		btn.button_pressed = active
		btn.modulate = Color(1, 1, 1, 1) if active else Color(0.78, 0.72, 0.66, 1)


func _refresh_hud_from_state() -> void:
	if AppContainer.player_state == null or AppContainer.content_db == null:
		return
	var ps: PlayerState = AppContainer.player_state
	_on_coins_changed(ps.coins)

	var xp_base: float = float(AppContainer.content_db.get_tuning_value("xp_curve_base", 50.0))
	var xp_exp: float = float(AppContainer.content_db.get_tuning_value("xp_curve_exponent", 1.45))
	var req_xp: int = PlayerState.xp_required_for_level(ps.level, xp_base, xp_exp)
	_on_xp_changed(ps.xp, req_xp, ps.level)

	var biome_id: String = String(ps.equipped_loadout.get("biome_id", "biome_pond"))
	_on_biome_changed(biome_id)

	if AppContainer.world_clock != null:
		_on_world_time_changed(AppContainer.get_world_snapshot())


func _on_coins_changed(new_coins: int) -> void:
	coins_label.text = str(new_coins)


func _on_xp_changed(new_xp: int, required_xp: int, level: int) -> void:
	level_label.text = "Lv %d" % level
	xp_bar.max_value = maxf(1.0, float(required_xp))
	xp_bar.value = clampf(float(new_xp), 0.0, float(required_xp))


func _on_level_up(new_level: int) -> void:
	_enqueue_toast("Level Up! Now Lv %d" % new_level, "achievement", true)


func _on_biome_changed(biome_id: String) -> void:
	if AppContainer.content_db == null:
		biome_pill_btn.text = "Pond"
		return
	var biome_def: Dictionary = AppContainer.content_db.get_biome(biome_id)
	var full_name: String = String(biome_def.get("name", biome_id))
	biome_pill_btn.text = full_name.replace("Whispering ", "").replace("Mossbrook ", "")


func _on_world_time_changed(snapshot: Dictionary) -> void:
	var season: String = String(snapshot.get("season", "spring")).capitalize()
	var day: int = int(snapshot.get("day", 1))
	var time_str: String = String(snapshot.get("formatted_time", "07:00"))
	var weather: String = String(snapshot.get("weather", "sunny"))
	time_label.text = "%s · D%d · %s" % [season, day, time_str]
	weather_label.text = weather.capitalize()
	weather_label.add_theme_color_override("font_color", WEATHER_COLORS.get(weather, Color.WHITE))


func _on_toast_requested(message: String, kind: String) -> void:
	_enqueue_toast(message, kind, false)


func _on_achievement_unlocked(achievement: Dictionary) -> void:
	var ach_name: String = String(achievement.get("name", "Achievement"))
	_enqueue_toast("Unlocked: %s!" % ach_name, "achievement", true)


func _enqueue_toast(message: String, kind: String, show_trophy: bool) -> void:
	_toast_queue.append({
		"message": message,
		"kind": kind,
		"trophy": show_trophy,
	})
	if _toast_timer <= 0.0:
		_show_next_toast()


func _show_next_toast() -> void:
	if _toast_queue.is_empty():
		return
	var item: Dictionary = _toast_queue.pop_front()
	var kind: String = String(item.get("kind", "info"))
	toast_label.text = String(item.get("message", ""))
	toast_icon.visible = bool(item.get("trophy", false))
	var sb: StyleBoxFlat = toast_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if sb != null:
		sb.bg_color = TOAST_ACCENTS.get(kind, TOAST_ACCENTS["info"])
	toast_panel.visible = true
	_toast_timer = 2.6
