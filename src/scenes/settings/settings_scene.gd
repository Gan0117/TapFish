class_name SettingsScene
extends Control
## Settings & preferences screen (FR-UX-005).
## Persists music/SFX volume, haptics, and language live via AppContainer.update_settings().

signal sfx_requested(sfx_name: String, pitch_scale: float)
signal replay_tutorial_requested()
signal account_deleted()

const PRIVACY_POLICY_URL: String = "https://gan0117.github.io/TapFish/privacy.html"

var _suppress_save: bool = false
var _is_deleting: bool = false

@onready var music_slider: HSlider = $MainVBox/Scroll/Content/AudioCard/AudioVBox/MusicRow/MusicSlider
@onready var music_val_label: Label = $MainVBox/Scroll/Content/AudioCard/AudioVBox/MusicRow/MusicValLabel
@onready var sfx_slider: HSlider = $MainVBox/Scroll/Content/AudioCard/AudioVBox/SfxRow/SfxSlider
@onready var sfx_val_label: Label = $MainVBox/Scroll/Content/AudioCard/AudioVBox/SfxRow/SfxValLabel
@onready var haptics_toggle: CheckButton = $MainVBox/Scroll/Content/AudioCard/AudioVBox/HapticsToggle
@onready var lang_opt: OptionButton = $MainVBox/Scroll/Content/LangCard/LangVBox/LangOpt
@onready var replay_tut_btn: Button = $MainVBox/Scroll/Content/ExtrasCard/ExtrasVBox/ReplayTutBtn
@onready var community_btn: Button = $MainVBox/Scroll/Content/ExtrasCard/ExtrasVBox/CommunityBtn
@onready var privacy_btn: Button = $MainVBox/Scroll/Content/AccountCard/AccountVBox/PrivacyBtn
@onready var delete_account_btn: Button = $MainVBox/Scroll/Content/AccountCard/AccountVBox/DeleteAccountBtn
@onready var delete_confirm_modal: ColorRect = $DeleteConfirmModal
@onready var cancel_delete_btn: Button = $DeleteConfirmModal/Card/VBox/BtnRow/CancelBtn
@onready var confirm_delete_btn: Button = $DeleteConfirmModal/Card/VBox/BtnRow/ConfirmDeleteBtn


func _ready() -> void:
	lang_opt.clear()
	lang_opt.add_item("English")
	lang_opt.add_item("中文 (Coming Soon)")

	music_slider.value_changed.connect(_on_audio_changed)
	sfx_slider.value_changed.connect(_on_audio_changed)
	haptics_toggle.toggled.connect(func(_on: bool) -> void: _commit_settings(true))
	lang_opt.item_selected.connect(func(_i: int) -> void: _commit_settings(true))
	replay_tut_btn.pressed.connect(func() -> void:
		sfx_requested.emit("ui_click", 1.0)
		replay_tutorial_requested.emit()
	)
	community_btn.pressed.connect(func() -> void:
		sfx_requested.emit("ui_click", 1.0)
		EventBus.navigate_requested.emit("community")
	)
	privacy_btn.pressed.connect(func() -> void:
		sfx_requested.emit("ui_click", 1.0)
		OS.shell_open(PRIVACY_POLICY_URL)
	)
	delete_account_btn.pressed.connect(func() -> void:
		sfx_requested.emit("ui_click", 0.95)
		delete_confirm_modal.visible = true
	)
	cancel_delete_btn.pressed.connect(func() -> void:
		if _is_deleting:
			return
		sfx_requested.emit("ui_click", 0.95)
		delete_confirm_modal.visible = false
	)
	confirm_delete_btn.pressed.connect(_on_confirm_delete_account_pressed)

	refresh()


func _on_confirm_delete_account_pressed() -> void:
	if _is_deleting:
		return
	_is_deleting = true
	confirm_delete_btn.disabled = true
	cancel_delete_btn.disabled = true
	confirm_delete_btn.text = "Deleting..."
	sfx_requested.emit("ui_click", 0.9)

	var res: Dictionary = await AppContainer.delete_account_and_reset_async()

	confirm_delete_btn.disabled = false
	cancel_delete_btn.disabled = false
	confirm_delete_btn.text = "Permanently Delete"
	delete_confirm_modal.visible = false
	_is_deleting = false

	if bool(res.get("ok", false)):
		EventBus.toast_requested.emit("Account & data deleted.", "info")
		refresh()
		account_deleted.emit()
	else:
		var err_raw: String = String(res.get("error", "delete_account_failed"))
		var msg: String = "Could not delete account: %s" % err_raw.replace("_", " ")
		if err_raw.begins_with("network_error"):
			msg = "Network error while deleting account. Please try again online."
		EventBus.toast_requested.emit(msg, "warn")


func refresh() -> void:
	if AppContainer.player_state == null:
		return
	_suppress_save = true
	var s: Dictionary = AppContainer.player_state.settings
	var mv: float = clampf(float(s.get("music_vol", 0.7)), 0.0, 1.0)
	var sv: float = clampf(float(s.get("sfx_vol", 0.85)), 0.0, 1.0)
	var hap: bool = bool(s.get("haptics_enabled", true))
	var lang: String = String(s.get("language", "en"))

	music_slider.value = mv
	sfx_slider.value = sv
	haptics_toggle.button_pressed = hap
	lang_opt.select(1 if lang == "zh" else 0)
	_update_labels(mv, sv)
	_suppress_save = false


func _on_audio_changed(_val: float) -> void:
	_update_labels(music_slider.value, sfx_slider.value)
	_commit_settings(false)


func _update_labels(mv: float, sv: float) -> void:
	music_val_label.text = "%d%%" % int(round(mv * 100.0))
	sfx_val_label.text = "%d%%" % int(round(sv * 100.0))


func _commit_settings(play_click: bool) -> void:
	if _suppress_save:
		return
	var lang_code: String = "zh" if lang_opt.selected == 1 else "en"
	AppContainer.update_settings(
		music_slider.value,
		sfx_slider.value,
		haptics_toggle.button_pressed,
		lang_code
	)
	if play_click:
		sfx_requested.emit("ui_click", 1.0)
