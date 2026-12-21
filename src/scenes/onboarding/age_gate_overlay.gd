class_name AgeGateOverlay
extends ColorRect
## Neutral, strict 13+ Age Gate overlay (FR-AGE-001, FR-AGE-002).
## Never pre-fills birth month or birth year. Persists permanent lock on under-13 entry.

signal gate_passed()

const MONTH_NAMES: Array[String] = [
	"January", "February", "March", "April", "May", "June",
	"July", "August", "September", "October", "November", "December",
]

var _years: Array[int] = []

@onready var input_card: PanelContainer = $InputCard
@onready var month_opt: OptionButton = $InputCard/VBox/MonthOpt
@onready var year_opt: OptionButton = $InputCard/VBox/YearOpt
@onready var confirm_btn: Button = $InputCard/VBox/ConfirmBtn

@onready var blocked_card: PanelContainer = $BlockedCard
@onready var exit_btn: Button = $BlockedCard/VBox/ExitBtn


func _ready() -> void:
	_populate_options()
	month_opt.item_selected.connect(func(_i: int) -> void: _update_confirm_state())
	year_opt.item_selected.connect(func(_i: int) -> void: _update_confirm_state())
	confirm_btn.pressed.connect(_on_confirm_pressed)
	exit_btn.pressed.connect(_on_exit_pressed)
	_update_confirm_state()


## Displays either the neutral input form or the permanent under-13 block screen.
func open_for_state(is_blocked: bool) -> void:
	visible = true
	if is_blocked:
		input_card.visible = false
		blocked_card.visible = true
	else:
		input_card.visible = true
		blocked_card.visible = false
		month_opt.select(0)
		year_opt.select(0)
		_update_confirm_state()


func _populate_options() -> void:
	month_opt.clear()
	month_opt.add_item("Select Month")
	for m_name: String in MONTH_NAMES:
		month_opt.add_item(m_name)
	month_opt.select(0)

	year_opt.clear()
	_years.clear()
	year_opt.add_item("Select Year")
	var current_year: int = int(Time.get_date_dict_from_system().get("year", 2026))
	var yr: int = current_year
	while yr >= 1920:
		_years.append(yr)
		year_opt.add_item(str(yr))
		yr -= 1
	year_opt.select(0)


func _update_confirm_state() -> void:
	confirm_btn.disabled = (month_opt.selected <= 0 or year_opt.selected <= 0)


func _on_confirm_pressed() -> void:
	if month_opt.selected <= 0 or year_opt.selected <= 0:
		return
	var selected_month: int = month_opt.selected
	var year_idx: int = year_opt.selected - 1
	if year_idx < 0 or year_idx >= _years.size():
		return
	var selected_year: int = _years[year_idx]

	var allowed: bool = AppContainer.verify_age_gate(selected_year, selected_month)
	if allowed:
		visible = false
		gate_passed.emit()
	else:
		input_card.visible = false
		blocked_card.visible = true


func _on_exit_pressed() -> void:
	get_tree().quit()
