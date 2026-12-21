class_name WardrobeScene
extends Control
## Wardrobe & Achievements view (FR-AVA-001..004, FR-ACH-001..003).
## Displays live layered 48x48 pixel-art avatar preview, cosmetic equip/buy tabs,
## locked achievement-exclusive badge tags (no Buy button!), and all 13 achievements.

signal sfx_requested(sfx_name: String, pitch_scale: float)

const AVATAR_DIR: String = "res://assets/art/avatars/"
const UI_DIR: String = "res://assets/art/ui/"

enum WardrobeTab {
	SPECIES,
	HATS,
	OUTFITS,
	ACCESSORIES,
	BADGES,
}

var _current_tab: WardrobeTab = WardrobeTab.SPECIES

@onready var preview_base: TextureRect = $MainVBox/PreviewCard/PreviewRow/AvatarStage/LayerBase
@onready var preview_outfit: TextureRect = $MainVBox/PreviewCard/PreviewRow/AvatarStage/LayerOutfit
@onready var preview_accessory: TextureRect = $MainVBox/PreviewCard/PreviewRow/AvatarStage/LayerAccessory
@onready var preview_hat: TextureRect = $MainVBox/PreviewCard/PreviewRow/AvatarStage/LayerHat
@onready var preview_name_label: Label = $MainVBox/PreviewCard/PreviewRow/InfoCol/AvatarNameLabel
@onready var preview_stats_label: Label = $MainVBox/PreviewCard/PreviewRow/InfoCol/AvatarStatsLabel

@onready var species_tab_btn: Button = $MainVBox/TabBar/SpeciesTabBtn
@onready var hats_tab_btn: Button = $MainVBox/TabBar/HatsTabBtn
@onready var outfits_tab_btn: Button = $MainVBox/TabBar/OutfitsTabBtn
@onready var acc_tab_btn: Button = $MainVBox/TabBar/AccTabBtn
@onready var badges_tab_btn: Button = $MainVBox/TabBar/BadgesTabBtn

@onready var item_list: VBoxContainer = $MainVBox/ItemScroll/ItemList


func _ready() -> void:
	species_tab_btn.pressed.connect(func() -> void: _switch_tab(WardrobeTab.SPECIES))
	hats_tab_btn.pressed.connect(func() -> void: _switch_tab(WardrobeTab.HATS))
	outfits_tab_btn.pressed.connect(func() -> void: _switch_tab(WardrobeTab.OUTFITS))
	acc_tab_btn.pressed.connect(func() -> void: _switch_tab(WardrobeTab.ACCESSORIES))
	badges_tab_btn.pressed.connect(func() -> void: _switch_tab(WardrobeTab.BADGES))

	EventBus.loadout_changed.connect(func(_k: String, _v: String) -> void: _on_state_updated())
	EventBus.coins_changed.connect(func(_c: int) -> void: _on_state_updated())
	EventBus.achievement_unlocked.connect(func(_a: Dictionary) -> void: _on_state_updated())
	EventBus.inventory_changed.connect(_on_state_updated)

	refresh()


func open_tab(tab_name: String) -> void:
	match tab_name.to_lower():
		"hats":
			_switch_tab(WardrobeTab.HATS)
		"outfits":
			_switch_tab(WardrobeTab.OUTFITS)
		"accessories":
			_switch_tab(WardrobeTab.ACCESSORIES)
		"badges", "achievements":
			_switch_tab(WardrobeTab.BADGES)
		_:
			_switch_tab(WardrobeTab.SPECIES)


func _switch_tab(tab: WardrobeTab) -> void:
	sfx_requested.emit("ui_click", 1.0)
	_current_tab = tab
	refresh()


func _on_state_updated() -> void:
	if visible:
		refresh()


func refresh() -> void:
	if AppContainer.content_db == null or AppContainer.player_state == null:
		return
	_update_tab_buttons()
	_refresh_avatar_preview()
	_rebuild_list()


func _update_tab_buttons() -> void:
	var pairs: Array = [
		[species_tab_btn, WardrobeTab.SPECIES],
		[hats_tab_btn, WardrobeTab.HATS],
		[outfits_tab_btn, WardrobeTab.OUTFITS],
		[acc_tab_btn, WardrobeTab.ACCESSORIES],
		[badges_tab_btn, WardrobeTab.BADGES],
	]
	for p: Array in pairs:
		var btn: Button = p[0] as Button
		var active: bool = (_current_tab == int(p[1]))
		btn.button_pressed = active
		btn.modulate = Color(1, 1, 1, 1) if active else Color(0.80, 0.75, 0.68, 1)


func _refresh_avatar_preview() -> void:
	var ps: PlayerState = AppContainer.player_state
	var lo: Dictionary = ps.equipped_loadout
	var animal_id: String = String(lo.get("animal_id", "animal_cat"))
	_apply_layer(preview_base, animal_id)
	_apply_layer(preview_outfit, String(lo.get("outfit_id", "")))
	_apply_layer(preview_accessory, String(lo.get("accessory_id", "")))
	_apply_layer(preview_hat, String(lo.get("hat_id", "")))

	var a_def: Dictionary = AppContainer.content_db.get_avatar(animal_id)
	preview_name_label.text = String(a_def.get("name", "Angler"))
	var unlocked_cnt: int = _count_unlocked_achievements()
	var total_ach: int = AppContainer.content_db.get_all_achievements().size()
	preview_stats_label.text = "Catches: %d · Badges: %d / %d" % [ps.total_catches, unlocked_cnt, total_ach]


func _apply_layer(rect: TextureRect, item_id: String) -> void:
	if item_id == "":
		rect.texture = null
		rect.visible = false
		return
	var tex: Texture2D = _load_texture(AVATAR_DIR + item_id + ".png")
	rect.texture = tex
	rect.visible = (tex != null)


func _rebuild_list() -> void:
	for child: Node in item_list.get_children():
		child.queue_free()

	match _current_tab:
		WardrobeTab.SPECIES:
			for avatar: Dictionary in AppContainer.content_db.get_all_avatars():
				item_list.add_child(_build_item_card("avatar", "animal", avatar, false))
		WardrobeTab.HATS:
			for hat: Dictionary in AppContainer.content_db.get_cosmetics_by_slot("hat"):
				item_list.add_child(_build_item_card("cosmetic", "hat", hat, true))
		WardrobeTab.OUTFITS:
			for outfit: Dictionary in AppContainer.content_db.get_cosmetics_by_slot("outfit"):
				item_list.add_child(_build_item_card("cosmetic", "outfit", outfit, true))
		WardrobeTab.ACCESSORIES:
			for acc: Dictionary in AppContainer.content_db.get_cosmetics_by_slot("accessory"):
				item_list.add_child(_build_item_card("cosmetic", "accessory", acc, true))
		WardrobeTab.BADGES:
			for ach: Dictionary in AppContainer.content_db.get_all_achievements():
				item_list.add_child(_build_achievement_card(ach))


func _build_item_card(
	item_type: String,
	slot_name: String,
	item: Dictionary,
	allow_unequip: bool
) -> PanelContainer:
	var item_id: String = String(item.get("id", ""))
	var item_name: String = String(item.get("name", item_id))
	var item_desc: String = String(item.get("description", ""))
	var price: int = int(item.get("price", 0))
	var is_exclusive: bool = bool(item.get("is_achievement_exclusive", false))
	var ps: PlayerState = AppContainer.player_state
	var is_owned: bool = ps.has_item(item_type, item_id)
	var is_equipped: bool = (String(ps.equipped_loadout.get("%s_id" % slot_name, "")) == item_id)

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(is_equipped, is_exclusive and not is_owned))

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var icon_box: PanelContainer = PanelContainer.new()
	var icon_sb: StyleBoxFlat = StyleBoxFlat.new()
	icon_sb.bg_color = Color(0.24, 0.34, 0.44, 0.22)
	icon_sb.border_width_left = 1
	icon_sb.border_width_top = 1
	icon_sb.border_width_right = 1
	icon_sb.border_width_bottom = 1
	icon_sb.border_color = Color(0.45, 0.28, 0.16, 0.7)
	icon_sb.content_margin_left = 3.0
	icon_sb.content_margin_right = 3.0
	icon_sb.content_margin_top = 3.0
	icon_sb.content_margin_bottom = 3.0
	icon_sb.anti_aliasing = false
	icon_box.add_theme_stylebox_override("panel", icon_sb)
	icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon_box)

	var icon: TextureRect = TextureRect.new()
	icon.texture = _load_texture(AVATAR_DIR + item_id + ".png")
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(44, 44)
	if is_exclusive and not is_owned:
		icon.modulate = Color(0.45, 0.42, 0.48, 0.85)
	icon_box.add_child(icon)

	var info_v: VBoxContainer = VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.add_theme_constant_override("separation", 2)
	row.add_child(info_v)

	var title_lbl: Label = Label.new()
	title_lbl.text = item_name
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.add_theme_color_override("font_color", Color(0.18, 0.11, 0.06, 1.0))
	title_lbl.clip_text = true
	info_v.add_child(title_lbl)

	if is_exclusive and not is_owned:
		var badge_tag: Label = Label.new()
		badge_tag.text = "Achievement Badge (徽章)"
		badge_tag.add_theme_font_size_override("font_size", 11)
		badge_tag.add_theme_color_override("font_color", Color(0.68, 0.42, 0.06, 1.0))
		info_v.add_child(badge_tag)

	var desc_lbl: Label = Label.new()
	desc_lbl.text = item_desc
	desc_lbl.add_theme_font_size_override("font_size", 11)
	desc_lbl.add_theme_color_override("font_color", Color(0.36, 0.25, 0.16, 1.0))
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_v.add_child(desc_lbl)

	# Right action control (NO Buy button for achievement-exclusive items per FR-ACH-003!)
	if is_equipped:
		if allow_unequip:
			var un_btn: Button = Button.new()
			un_btn.custom_minimum_size = Vector2(76, 44)
			un_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			un_btn.text = "Remove"
			un_btn.add_theme_font_size_override("font_size", 11)
			un_btn.pressed.connect(func() -> void:
				sfx_requested.emit("ui_click", 0.95)
				AppContainer.equip_item(slot_name, "")
			)
			row.add_child(un_btn)
		else:
			var eqd_btn: Button = Button.new()
			eqd_btn.custom_minimum_size = Vector2(76, 44)
			eqd_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			eqd_btn.text = "Worn"
			eqd_btn.disabled = true
			eqd_btn.add_theme_font_size_override("font_size", 11)
			row.add_child(eqd_btn)
	elif is_owned:
		var eq_btn: Button = Button.new()
		eq_btn.custom_minimum_size = Vector2(76, 44)
		eq_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		eq_btn.text = "Wear"
		eq_btn.theme_type_variation = &"PrimaryButton"
		eq_btn.add_theme_font_size_override("font_size", 11)
		eq_btn.pressed.connect(func() -> void:
			sfx_requested.emit("ui_click", 1.05)
			AppContainer.equip_item(slot_name, item_id)
		)
		row.add_child(eq_btn)
	elif is_exclusive:
		var lock_pill: PanelContainer = PanelContainer.new()
		var l_sb: StyleBoxFlat = StyleBoxFlat.new()
		l_sb.bg_color = Color(0.55, 0.38, 0.14, 0.92)
		l_sb.content_margin_left = 8.0
		l_sb.content_margin_right = 8.0
		l_sb.content_margin_top = 6.0
		l_sb.content_margin_bottom = 6.0
		l_sb.corner_radius_top_left = 3
		l_sb.corner_radius_top_right = 3
		l_sb.corner_radius_bottom_left = 3
		l_sb.corner_radius_bottom_right = 3
		l_sb.anti_aliasing = false
		lock_pill.add_theme_stylebox_override("panel", l_sb)
		lock_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var l_lbl: Label = Label.new()
		l_lbl.text = "Badge\nOnly"
		l_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_lbl.add_theme_font_size_override("font_size", 11)
		l_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.80, 1.0))
		lock_pill.add_child(l_lbl)
		row.add_child(lock_pill)
	else:
		var buy_btn: Button = Button.new()
		buy_btn.custom_minimum_size = Vector2(76, 44)
		buy_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		buy_btn.text = "%dc" % price
		buy_btn.disabled = (ps.coins < price)
		buy_btn.theme_type_variation = &"PrimaryButton"
		buy_btn.add_theme_font_size_override("font_size", 11)
		buy_btn.pressed.connect(func() -> void:
			sfx_requested.emit("ui_click", 1.0)
			var res: Dictionary = AppContainer.buy_item(item_type, item_id, 1)
			if bool(res.get("ok", false)):
				AppContainer.equip_item(slot_name, item_id)
				EventBus.toast_requested.emit("Unlocked %s!" % item_name, "info")
			else:
				EventBus.toast_requested.emit("Not enough coins", "warn")
		)
		row.add_child(buy_btn)

	return card


func _build_achievement_card(ach: Dictionary) -> PanelContainer:
	var ach_id: String = String(ach.get("id", ""))
	var ach_name: String = String(ach.get("name", ach_id))
	var ach_desc: String = String(ach.get("description", ""))
	var target: int = maxi(1, int(ach.get("target", 1)))
	var reward_coins: int = int(ach.get("reward_coins", 0))
	var reward_item_id: String = String(ach.get("reward_item_id", ""))
	var reward_item_type: String = String(ach.get("reward_item_type", ""))

	var ps: PlayerState = AppContainer.player_state
	var unlocked: bool = ps.is_achievement_unlocked(ach_id)
	var current_prog: int = _compute_live_progress(ach, ps, unlocked)

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(unlocked, false))

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var icon: TextureRect = TextureRect.new()
	var icon_path: String = UI_DIR + ("icon_trophy.png" if unlocked else "icon_badge.png")
	icon.texture = _load_texture(icon_path)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(36, 36)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not unlocked:
		icon.modulate = Color(0.55, 0.50, 0.45, 0.72)
	row.add_child(icon)

	var info_v: VBoxContainer = VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.add_theme_constant_override("separation", 3)
	row.add_child(info_v)

	var title_row: HBoxContainer = HBoxContainer.new()
	info_v.add_child(title_row)

	var title_lbl: Label = Label.new()
	title_lbl.text = ("%s ✓" % ach_name) if unlocked else ach_name
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.add_theme_color_override("font_color", Color(0.18, 0.42, 0.16, 1.0) if unlocked else Color(0.18, 0.11, 0.06, 1.0))
	title_row.add_child(title_lbl)

	var prog_lbl: Label = Label.new()
	prog_lbl.text = "%d / %d" % [current_prog, target]
	prog_lbl.add_theme_font_size_override("font_size", 11)
	prog_lbl.add_theme_color_override("font_color", Color(0.36, 0.25, 0.16, 1.0))
	title_row.add_child(prog_lbl)

	var desc_lbl: Label = Label.new()
	desc_lbl.text = ach_desc
	desc_lbl.add_theme_font_size_override("font_size", 11)
	desc_lbl.add_theme_color_override("font_color", Color(0.34, 0.24, 0.16, 1.0))
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_v.add_child(desc_lbl)

	var bar: ProgressBar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 10)
	bar.max_value = float(target)
	bar.value = float(clampi(current_prog, 0, target))
	bar.show_percentage = false
	info_v.add_child(bar)

	var rewards: Array[String] = []
	if reward_coins > 0:
		rewards.append("+%dc" % reward_coins)
	if reward_item_id != "":
		var r_def: Dictionary = AppContainer.content_db.get_item(reward_item_type, reward_item_id)
		rewards.append("Badge: %s" % String(r_def.get("name", reward_item_id)))
	if not rewards.is_empty():
		var rew_lbl: Label = Label.new()
		rew_lbl.text = "Reward: %s" % " · ".join(rewards)
		rew_lbl.add_theme_font_size_override("font_size", 11)
		rew_lbl.add_theme_color_override("font_color", Color(0.62, 0.38, 0.08, 1.0))
		rew_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_v.add_child(rew_lbl)

	return card


func _compute_live_progress(ach: Dictionary, ps: PlayerState, unlocked: bool) -> int:
	var target: int = maxi(1, int(ach.get("target", 1)))
	if unlocked:
		return target
	var ctype: String = String(ach.get("condition_type", ""))
	match ctype:
		"total_catches":
			return mini(ps.total_catches, target)
		"unique_species":
			return mini(ps.get_unique_species_count(), target)
		"rare_catches":
			return mini(ps.rare_catches, target)
		"legendary_catches":
			return mini(ps.legendary_catches, target)
		"species_all_three_sizes":
			return mini(ps.get_species_with_all_sizes_count(), target)
		_:
			var ach_id: String = String(ach.get("id", ""))
			if ps.achievement_progress.has(ach_id):
				return mini(int((ps.achievement_progress[ach_id] as Dictionary).get("progress", 0)), target)
			return 0


func _count_unlocked_achievements() -> int:
	var cnt: int = 0
	for ach: Dictionary in AppContainer.content_db.get_all_achievements():
		if AppContainer.player_state.is_achievement_unlocked(String(ach.get("id", ""))):
			cnt += 1
	return cnt


func _make_card_style(highlight: bool, exclusive_locked: bool) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	if highlight:
		sb.bg_color = Color(0.99, 0.94, 0.80, 1.0)
		sb.border_color = Color(0.88, 0.62, 0.16, 1.0)
	elif exclusive_locked:
		sb.bg_color = Color(0.90, 0.85, 0.76, 0.95)
		sb.border_color = Color(0.62, 0.44, 0.18, 1.0)
	else:
		sb.bg_color = Color(0.957, 0.894, 0.757, 1.0)
		sb.border_color = Color(0.451, 0.278, 0.165, 1.0)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 3
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.anti_aliasing = false
	return sb


func _load_texture(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
