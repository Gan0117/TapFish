class_name MainScene
extends Control
## Root TapFish portrait shell (360x640, v0.6 top-down pixel sandbox).
## FishingScene runs full-bleed behind a minimal floating TopHud (Avatar/Lv | Biome Pill | [≡] Menu).
## Secondary views (Market, Fishdex, Wardrobe, Community, Settings) open cleanly below TopHud
## with a slim "← Back to Pier" footer bar.

const AVATAR_DIR: String = "res://assets/art/avatars/"

const WEATHER_COLORS: Dictionary = {
	"sunny": Color(0.56, 0.36, 0.06, 1.0),
	"rainy": Color(0.16, 0.38, 0.68, 1.0),
	"stormy": Color(0.42, 0.22, 0.66, 1.0),
}

const BIOME_PILL_LABELS: Dictionary = {
	"biome_pond": "Lake ▾",
	"biome_river": "River ▾",
	"biome_ocean": "Ocean ▾",
}

const TOAST_ACCENTS: Dictionary = {
	"info": Color(0.32, 0.56, 0.78, 0.96),
	"coin": Color(0.82, 0.58, 0.14, 0.96),
	"warn": Color(0.80, 0.34, 0.24, 0.96),
	"achievement": Color(0.68, 0.48, 0.10, 0.98),
}

const DRAWER_WIDTH: float = 252.0

var _current_route: String = "fishing"
var _toast_timer: float = 0.0
var _toast_queue: Array[Dictionary] = []
var _drawer_tween: Tween = null
var _is_drawer_open: bool = false

@onready var audio_manager: AudioManager = $AudioManager
@onready var safe_area: MarginContainer = $SafeArea

# Full-bleed fishing view
@onready var fishing_scene: FishingScene = $FishingScene

# Minimal Top HUD
@onready var hud_avatar_icon: TextureRect = $SafeArea/RootLayout/TopHud/RowTop/PlayerCluster/AvatarFrame/HudAvatarIcon
@onready var level_label: Label = $SafeArea/RootLayout/TopHud/RowTop/PlayerCluster/LevelLabel
@onready var biome_pill_btn: Button = $SafeArea/RootLayout/TopHud/RowTop/BiomePillBtn
@onready var menu_btn: Button = $SafeArea/RootLayout/TopHud/RowTop/MenuBtn

# Secondary view stack & Back footer
@onready var sub_view_area: Control = $SafeArea/RootLayout/SubViewArea
@onready var market_scene: MarketScene = $SafeArea/RootLayout/SubViewArea/MarketScene
@onready var fishdex_scene: FishdexScene = $SafeArea/RootLayout/SubViewArea/FishdexScene
@onready var wardrobe_scene: WardrobeScene = $SafeArea/RootLayout/SubViewArea/WardrobeScene
@onready var community_scene: CommunityScene = $SafeArea/RootLayout/SubViewArea/CommunityScene
@onready var settings_scene: SettingsScene = $SafeArea/RootLayout/SubViewArea/SettingsScene
@onready var back_bar: PanelContainer = $SafeArea/RootLayout/BackBar
@onready var back_to_pier_btn: Button = $SafeArea/RootLayout/BackBar/BackToPierBtn

# Right-side Hamburger Menu Drawer
@onready var menu_drawer_overlay: Control = $MenuDrawerOverlay
@onready var drawer_backdrop: ColorRect = $MenuDrawerOverlay/Backdrop
@onready var drawer_backdrop_btn: Button = $MenuDrawerOverlay/BackdropBtn
@onready var drawer_panel: PanelContainer = $MenuDrawerOverlay/DrawerPanel
@onready var close_drawer_btn: Button = $MenuDrawerOverlay/DrawerPanel/DrawerVBox/HeaderRow/CloseDrawerBtn
@onready var coins_label: Label = $MenuDrawerOverlay/DrawerPanel/DrawerVBox/SummaryCard/SummaryVBox/CoinsRow/CoinsLabel
@onready var weather_label: Label = $MenuDrawerOverlay/DrawerPanel/DrawerVBox/SummaryCard/SummaryVBox/CoinsRow/WeatherLabel
@onready var time_label: Label = $MenuDrawerOverlay/DrawerPanel/DrawerVBox/SummaryCard/SummaryVBox/TimeLabel
@onready var drawer_level_label: Label = $MenuDrawerOverlay/DrawerPanel/DrawerVBox/SummaryCard/SummaryVBox/XpRow/DrawerLevelLabel
@onready var xp_bar: ProgressBar = $MenuDrawerOverlay/DrawerPanel/DrawerVBox/SummaryCard/SummaryVBox/XpRow/XpBar

@onready var fish_nav_btn: Button = $MenuDrawerOverlay/DrawerPanel/DrawerVBox/NavScroll/NavList/FishNavBtn
@onready var market_nav_btn: Button = $MenuDrawerOverlay/DrawerPanel/DrawerVBox/NavScroll/NavList/MarketNavBtn
@onready var fishdex_nav_btn: Button = $MenuDrawerOverlay/DrawerPanel/DrawerVBox/NavScroll/NavList/FishdexNavBtn
@onready var wardrobe_nav_btn: Button = $MenuDrawerOverlay/DrawerPanel/DrawerVBox/NavScroll/NavList/WardrobeNavBtn
@onready var community_nav_btn: Button = $MenuDrawerOverlay/DrawerPanel/DrawerVBox/NavScroll/NavList/CommunityNavBtn
@onready var settings_nav_btn: Button = $MenuDrawerOverlay/DrawerPanel/DrawerVBox/NavScroll/NavList/SettingsNavBtn

# Overlays
@onready var toast_panel: PanelContainer = $ToastLayer/ToastPanel
@onready var toast_icon: TextureRect = $ToastLayer/ToastPanel/ToastRow/ToastIcon
@onready var toast_label: Label = $ToastLayer/ToastPanel/ToastRow/ToastLabel
@onready var age_gate_overlay: AgeGateOverlay = $AgeGateOverlay
@onready var onboarding_overlay: OnboardingOverlay = $OnboardingOverlay
@onready var intro_overlay: IntroOverlay = $IntroOverlay


func _ready() -> void:
	_apply_safe_area_insets()
	_connect_signals()
	_refresh_hud_from_state()
	navigate_to("fishing")
	AppContainer.set_active_simulation(false)
	intro_overlay.play_intro()


func _exit_tree() -> void:
	if _drawer_tween != null and _drawer_tween.is_valid():
		_drawer_tween.kill()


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
	var sb: StyleBoxFlat = drawer_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if sb != null:
		sb.content_margin_top = float(maxi(14, top_in + 8))
		sb.content_margin_bottom = float(maxi(14, bottom_in + 8))


func _connect_signals() -> void:
	biome_pill_btn.pressed.connect(func() -> void:
		audio_manager.play_sfx("ui_click")
		_close_menu_drawer()
		if _current_route != "fishing":
			navigate_to("fishing")
		fishing_scene.open_biome_selector()
	)
	menu_btn.pressed.connect(func() -> void:
		audio_manager.play_sfx("ui_click")
		_toggle_menu_drawer()
	)
	close_drawer_btn.pressed.connect(func() -> void:
		audio_manager.play_sfx("ui_click", 0.95)
		_close_menu_drawer()
	)
	drawer_backdrop_btn.pressed.connect(func() -> void:
		audio_manager.play_sfx("ui_click", 0.95)
		_close_menu_drawer()
	)
	back_to_pier_btn.pressed.connect(func() -> void:
		audio_manager.play_sfx("ui_click")
		navigate_to("fishing")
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
	settings_scene.account_deleted.connect(func() -> void:
		_refresh_hud_from_state()
		navigate_to("fishing")
		_check_startup_gates()
	)

	age_gate_overlay.gate_passed.connect(_on_age_gate_passed)
	onboarding_overlay.onboarding_finished.connect(_on_onboarding_finished)
	intro_overlay.intro_finished.connect(_check_startup_gates)

	EventBus.coins_changed.connect(_on_coins_changed)
	EventBus.xp_changed.connect(_on_xp_changed)
	EventBus.level_up.connect(_on_level_up)
	EventBus.world_time_changed.connect(_on_world_time_changed)
	EventBus.biome_changed.connect(_on_biome_changed)
	EventBus.loadout_changed.connect(_on_loadout_changed)
	EventBus.toast_requested.connect(_on_toast_requested)
	EventBus.achievement_unlocked.connect(_on_achievement_unlocked)
	EventBus.navigate_requested.connect(navigate_to)


func _toggle_menu_drawer() -> void:
	if _is_drawer_open:
		_close_menu_drawer()
	else:
		_open_menu_drawer()


func _open_menu_drawer() -> void:
	_refresh_hud_from_state()
	var was_visible: bool = menu_drawer_overlay.visible
	_is_drawer_open = true
	menu_drawer_overlay.visible = true
	if _drawer_tween != null and _drawer_tween.is_valid():
		_drawer_tween.kill()
	if DisplayServer.get_name() == "headless":
		drawer_panel.offset_left = -DRAWER_WIDTH
		drawer_panel.offset_right = 0.0
		drawer_backdrop.color.a = 0.56
		return
	if not was_visible:
		drawer_panel.offset_left = 0.0
		drawer_panel.offset_right = DRAWER_WIDTH
		drawer_backdrop.color.a = 0.0
	_drawer_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_drawer_tween.tween_property(drawer_panel, "offset_left", -DRAWER_WIDTH, 0.22)
	_drawer_tween.tween_property(drawer_panel, "offset_right", 0.0, 0.22)
	_drawer_tween.tween_property(drawer_backdrop, "color:a", 0.56, 0.22)


func _close_menu_drawer(instant: bool = false) -> void:
	_is_drawer_open = false
	if _drawer_tween != null and _drawer_tween.is_valid():
		_drawer_tween.kill()
	if instant or DisplayServer.get_name() == "headless" or not menu_drawer_overlay.visible:
		drawer_panel.offset_left = 0.0
		drawer_panel.offset_right = DRAWER_WIDTH
		drawer_backdrop.color.a = 0.0
		menu_drawer_overlay.visible = false
		return
	_drawer_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_drawer_tween.tween_property(drawer_panel, "offset_left", 0.0, 0.18)
	_drawer_tween.tween_property(drawer_panel, "offset_right", DRAWER_WIDTH, 0.18)
	_drawer_tween.tween_property(drawer_backdrop, "color:a", 0.0, 0.18)
	_drawer_tween.finished.connect(func() -> void:
		if not _is_drawer_open:
			menu_drawer_overlay.visible = false
	)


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
		_refresh_hud_avatar()
		fishing_scene.play_walk_in()


func _on_onboarding_finished() -> void:
	AppContainer.set_active_simulation(true)
	_refresh_hud_avatar()
	fishing_scene.refresh_all()
	navigate_to("fishing")
	fishing_scene.play_walk_in()


## Switches exclusively across the 6 views: fishing, market, fishdex, wardrobe, community, settings.
func navigate_to(route: String) -> void:
	_close_menu_drawer()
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
	sub_view_area.visible = not show_fish
	back_bar.visible = not show_fish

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
		btn.modulate = Color(1, 1, 1, 1) if active else Color(0.84, 0.78, 0.72, 1)


func _refresh_hud_from_state() -> void:
	if AppContainer.player_state == null or AppContainer.content_db == null:
		return
	var ps: PlayerState = AppContainer.player_state
	_on_coins_changed(ps.coins)
	_refresh_hud_avatar()

	var xp_base: float = float(AppContainer.content_db.get_tuning_value("xp_curve_base", 50.0))
	var xp_exp: float = float(AppContainer.content_db.get_tuning_value("xp_curve_exponent", 1.45))
	var req_xp: int = PlayerState.xp_required_for_level(ps.level, xp_base, xp_exp)
	_on_xp_changed(ps.xp, req_xp, ps.level)

	var biome_id: String = String(ps.equipped_loadout.get("biome_id", "biome_pond"))
	_on_biome_changed(biome_id)

	if AppContainer.world_clock != null:
		_on_world_time_changed(AppContainer.get_world_snapshot())


func _refresh_hud_avatar() -> void:
	if AppContainer.player_state == null:
		return
	var animal_id: String = String(AppContainer.player_state.equipped_loadout.get("animal_id", "animal_cat"))
	var tex_path: String = "%s%s.png" % [AVATAR_DIR, animal_id]
	if ResourceLoader.exists(tex_path):
		hud_avatar_icon.texture = load(tex_path) as Texture2D


func _on_loadout_changed(slot_key: String, _item_id: String) -> void:
	if slot_key == "animal_id":
		_refresh_hud_avatar()


func _on_coins_changed(new_coins: int) -> void:
	coins_label.text = str(new_coins)


func _on_xp_changed(new_xp: int, required_xp: int, level: int) -> void:
	var txt: String = "Lv %d" % level
	level_label.text = txt
	drawer_level_label.text = txt
	xp_bar.max_value = maxf(1.0, float(required_xp))
	xp_bar.value = clampf(float(new_xp), 0.0, float(required_xp))


func _on_level_up(new_level: int) -> void:
	_enqueue_toast("Level Up! Now Lv %d" % new_level, "achievement", true)


func _on_biome_changed(biome_id: String) -> void:
	if BIOME_PILL_LABELS.has(biome_id):
		biome_pill_btn.text = String(BIOME_PILL_LABELS[biome_id])
		return
	if AppContainer.content_db == null:
		biome_pill_btn.text = "Lake ▾"
		return
	var biome_def: Dictionary = AppContainer.content_db.get_biome(biome_id)
	var full_name: String = String(biome_def.get("name", biome_id))
	biome_pill_btn.text = "%s ▾" % full_name.replace("Whispering ", "").replace("Mossbrook ", "")


func _on_world_time_changed(snapshot: Dictionary) -> void:
	var season: String = String(snapshot.get("season", "spring")).capitalize()
	var day: int = int(snapshot.get("day", 1))
	var time_str: String = String(snapshot.get("formatted_time", "07:00"))
	var weather: String = String(snapshot.get("weather", "sunny"))
	var is_harvest: bool = bool(snapshot.get("bumper_harvest", false))
	var text_str: String = "%s · D%d · %s" % [season, day, time_str]
	if is_harvest:
		var mins: int = maxi(1, int(ceil(float(snapshot.get("bumper_harvest_minutes_left", 0.0)))))
		text_str += " · ★ Harvest %dm" % mins
		time_label.add_theme_color_override("font_color", Color(0.72, 0.44, 0.04, 1.0))
	else:
		time_label.add_theme_color_override("font_color", Color(0.32, 0.21, 0.12, 1.0))
	time_label.text = text_str
	weather_label.text = weather.capitalize()
	weather_label.add_theme_color_override("font_color", WEATHER_COLORS.get(weather, Color(0.32, 0.21, 0.12, 1.0)))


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
