class_name IntroOverlay
extends Control
## Cozy ~1-second startup intro animation displaying the TapFish golden carp emblem,
## title, and tagline before handing off to the age gate / onboarding flow.

signal intro_finished()

var _tween: Tween = null
var _base_content_y: float = 0.0
var _base_emblem_y: float = 0.0
var _base_captured: bool = false

@onready var content_group: VBoxContainer = $CenterWrapper/ContentGroup
@onready var emblem: TextureRect = $CenterWrapper/ContentGroup/EmblemFrame/EmblemSlot/Emblem
@onready var title_label: Label = $CenterWrapper/ContentGroup/TitleLabel
@onready var subtitle_label: Label = $CenterWrapper/ContentGroup/SubtitleLabel


func _exit_tree() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


## Plays the ~1.02s intro tween, or completes immediately in headless mode.
func play_intro() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		intro_finished.emit()
		return

	if _tween != null and _tween.is_valid():
		_tween.kill()

	visible = true
	modulate = Color(1.0, 1.0, 1.0, 1.0)
	mouse_filter = Control.MOUSE_FILTER_STOP

	if not _base_captured:
		_base_content_y = content_group.position.y
		_base_emblem_y = emblem.position.y
		_base_captured = true

	content_group.pivot_offset = content_group.size * 0.5
	content_group.modulate = Color(1.0, 1.0, 1.0, 0.0)
	content_group.scale = Vector2(0.85, 0.85)
	content_group.position.y = _base_content_y + 14.0
	emblem.position.y = _base_emblem_y

	_tween = create_tween()

	# 0.00s - 0.30s: Fade in, gentle scale pop, subtle upward float
	_tween.set_parallel(true)
	_tween.tween_property(content_group, "modulate:a", 1.0, 0.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(content_group, "scale", Vector2(1.0, 1.0), 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(content_group, "position:y", _base_content_y, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	# 0.30s - 0.72s: Gentle hold with subtle water bob on the emblem
	_tween.set_parallel(false)
	_tween.tween_property(emblem, "position:y", _base_emblem_y - 5.0, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(emblem, "position:y", _base_emblem_y + 3.0, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(emblem, "position:y", _base_emblem_y, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# 0.72s - 1.02s: Smooth fade-out
	_tween.tween_property(self, "modulate:a", 0.0, 0.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_finish_intro)


func _finish_intro() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro_finished.emit()
