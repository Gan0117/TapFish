class_name OnboardingOverlay
extends ColorRect
## Handles Starter Animal selection (FR-AVA-002) and the 3-step FTUE tutorial (FR-UX-004).

signal onboarding_finished()
signal sfx_requested(sfx_name: String, pitch_scale: float)

const AVATAR_DIR: String = "res://assets/art/avatars/"
const UI_DIR: String = "res://assets/art/ui/"

const TUTORIAL_STEPS: Array[Dictionary] = [
	{
		"title": "1. Hold to Cast",
		"body": "Press and hold in the lower water zone to charge your cast.\n\nRelease inside the gold sweet spot for a better catch!",
		"icon": "bobber_water.png",
	},
	{
		"title": "2. Tap on Bite (!)",
		"body": "When your bobber splashes and '!' appears, tap quickly to hook the fish.\n\nIf you miss a bite, your bait is kept safely!",
		"icon": "alert_bang.png",
	},
	{
		"title": "3. Reel It In!",
		"body": "Hold to lift the green Catch Bar and release to let it drop.\n\nKeep the fish inside the bar until the meter fills!",
		"icon": "icon_fish.png",
	},
]

var _selected_animal_id: String = "animal_cat"
var _tut_index: int = 0
var _animal_buttons: Dictionary = {}

@onready var starter_card: PanelContainer = $StarterCard
@onready var animal_grid: GridContainer = $StarterCard/VBox/AnimalGrid
@onready var animal_desc_label: Label = $StarterCard/VBox/AnimalDescLabel
@onready var pick_starter_btn: Button = $StarterCard/VBox/PickStarterBtn

@onready var tutorial_card: PanelContainer = $TutorialCard
@onready var tut_step_label: Label = $TutorialCard/VBox/TutStepLabel
@onready var tut_icon: TextureRect = $TutorialCard/VBox/IconFrame/TutIcon
@onready var tut_title_label: Label = $TutorialCard/VBox/TutTitleLabel
@onready var tut_body_label: Label = $TutorialCard/VBox/TutBodyLabel
@onready var tut_next_btn: Button = $TutorialCard/VBox/TutNextBtn


func _ready() -> void:
	pick_starter_btn.pressed.connect(_on_pick_starter_pressed)
	tut_next_btn.pressed.connect(_on_tut_next_pressed)
	_build_starter_grid()


## Starts the appropriate onboarding flow based on PlayerState flags.
func open_flow(need_starter: bool, need_tutorial: bool) -> void:
	if not need_starter and not need_tutorial:
		visible = false
		return
	visible = true
	if need_starter:
		_build_starter_grid()
		starter_card.visible = true
		tutorial_card.visible = false
	else:
		_open_tutorial_step(0)


## Replays only the 3-step FTUE tutorial (e.g. from Settings).
func open_tutorial_only() -> void:
	visible = true
	starter_card.visible = false
	_open_tutorial_step(0)


func _build_starter_grid() -> void:
	if AppContainer.content_db == null:
		return
	for child: Node in animal_grid.get_children():
		child.queue_free()
	_animal_buttons.clear()

	var starters: Array[Dictionary] = AppContainer.content_db.get_starter_avatars()
	if not starters.is_empty():
		var valid: bool = false
		for s: Dictionary in starters:
			if String(s.get("id", "")) == _selected_animal_id:
				valid = true
				break
		if not valid:
			_selected_animal_id = String(starters[0].get("id", "animal_cat"))

	for avatar: Dictionary in starters:
		var a_id: String = String(avatar.get("id", ""))
		var a_name: String = String(avatar.get("name", a_id))
		var a_desc: String = String(avatar.get("description", ""))

		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(92, 92)
		btn.toggle_mode = true
		btn.button_pressed = (a_id == _selected_animal_id)
		btn.add_theme_font_size_override("font_size", 11)
		btn.text = a_name.split(" ")[-1]
		btn.icon = _load_texture(AVATAR_DIR + a_id + ".png")
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.expand_icon = true
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		btn.pressed.connect(func() -> void:
			sfx_requested.emit("ui_click", 1.05)
			_select_animal(a_id, a_desc)
		)
		animal_grid.add_child(btn)
		_animal_buttons[a_id] = btn
		if a_id == _selected_animal_id:
			animal_desc_label.text = "%s: %s" % [a_name, a_desc]

	_highlight_selected_animal()


func _select_animal(a_id: String, a_desc: String) -> void:
	_selected_animal_id = a_id
	var a_def: Dictionary = AppContainer.content_db.get_avatar(a_id)
	var a_name: String = String(a_def.get("name", a_id))
	animal_desc_label.text = "%s: %s" % [a_name, a_desc]
	_highlight_selected_animal()


func _highlight_selected_animal() -> void:
	for k: String in _animal_buttons.keys():
		var btn: Button = _animal_buttons[k] as Button
		var selected: bool = (k == _selected_animal_id)
		btn.button_pressed = selected
		btn.modulate = Color(1.0, 0.96, 0.78, 1.0) if selected else Color(0.84, 0.80, 0.74, 0.92)


func _on_pick_starter_pressed() -> void:
	sfx_requested.emit("ui_click", 1.08)
	AppContainer.select_starter_animal(_selected_animal_id)
	if not AppContainer.player_state.tutorial_completed:
		starter_card.visible = false
		_open_tutorial_step(0)
	else:
		visible = false
		onboarding_finished.emit()


func _open_tutorial_step(idx: int) -> void:
	_tut_index = clampi(idx, 0, TUTORIAL_STEPS.size() - 1)
	var step: Dictionary = TUTORIAL_STEPS[_tut_index]
	starter_card.visible = false
	tutorial_card.visible = true
	tut_step_label.text = "Guide %d / %d" % [_tut_index + 1, TUTORIAL_STEPS.size()]
	tut_title_label.text = String(step.get("title", ""))
	tut_body_label.text = String(step.get("body", ""))
	tut_icon.texture = _load_texture(UI_DIR + String(step.get("icon", "icon_fish.png")))
	if _tut_index >= TUTORIAL_STEPS.size() - 1:
		tut_next_btn.text = "Start Fishing!"
	else:
		tut_next_btn.text = "Next"


func _on_tut_next_pressed() -> void:
	sfx_requested.emit("ui_click", 1.05)
	if _tut_index < TUTORIAL_STEPS.size() - 1:
		_open_tutorial_step(_tut_index + 1)
	else:
		AppContainer.complete_tutorial()
		visible = false
		onboarding_finished.emit()


func _load_texture(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
