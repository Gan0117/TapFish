class_name MarketScene
extends Control
## Market UI featuring Daily Bonus Fish banner, Sell tab (with Favorite lock & confirm dialog),
## and Buy tab for Poles, Bait, and Bobbers (strictly excluding achievement-exclusive items, FR-ACH-003).

signal sfx_requested(sfx_name: String, pitch_scale: float)

const FISH_DIR: String = "res://assets/art/fish/"
const ITEM_DIR: String = "res://assets/art/items/"
const UI_DIR: String = "res://assets/art/ui/"

const RARITY_COLORS: Dictionary = {
	"common": Color(0.55, 0.50, 0.42, 1.0),
	"rare": Color(0.24, 0.53, 0.85, 1.0),
	"legendary": Color(0.88, 0.62, 0.14, 1.0),
}

enum MarketTab {
	SELL,
	BUY,
}

var _current_tab: MarketTab = MarketTab.SELL
var _pending_fav_sell: Dictionary = {}

@onready var bonus_icon: TextureRect = $MainVBox/BonusBanner/BonusRow/BonusIcon
@onready var bonus_title: Label = $MainVBox/BonusBanner/BonusRow/BonusTextCol/BonusTitle
@onready var bonus_sub: Label = $MainVBox/BonusBanner/BonusRow/BonusTextCol/BonusSub

@onready var sell_tab_btn: Button = $MainVBox/TabBar/SellTabBtn
@onready var buy_tab_btn: Button = $MainVBox/TabBar/BuyTabBtn

@onready var sell_view: VBoxContainer = $MainVBox/SellView
@onready var sell_all_btn: Button = $MainVBox/SellView/SellAllBtn
@onready var sell_list: VBoxContainer = $MainVBox/SellView/SellScroll/SellList
@onready var sell_empty_label: Label = $MainVBox/SellView/SellEmptyLabel

@onready var buy_view: VBoxContainer = $MainVBox/BuyView
@onready var buy_list: VBoxContainer = $MainVBox/BuyView/BuyScroll/BuyList

@onready var confirm_dialog: ColorRect = $ConfirmFavDialog
@onready var confirm_body_label: Label = $ConfirmFavDialog/ConfirmCard/ConfirmVBox/ConfirmBody
@onready var confirm_cancel_btn: Button = $ConfirmFavDialog/ConfirmCard/ConfirmVBox/BtnRow/CancelBtn
@onready var confirm_sell_btn: Button = $ConfirmFavDialog/ConfirmCard/ConfirmVBox/BtnRow/ConfirmSellBtn


func _ready() -> void:
	sell_tab_btn.pressed.connect(func() -> void: _switch_tab(MarketTab.SELL))
	buy_tab_btn.pressed.connect(func() -> void: _switch_tab(MarketTab.BUY))
	sell_all_btn.pressed.connect(_on_sell_all_pressed)
	confirm_cancel_btn.pressed.connect(_on_confirm_cancel)
	confirm_sell_btn.pressed.connect(_on_confirm_sell)

	EventBus.inventory_changed.connect(_on_state_updated)
	EventBus.coins_changed.connect(func(_c: int) -> void: _on_state_updated())
	EventBus.loadout_changed.connect(func(_k: String, _v: String) -> void: _on_state_updated())

	refresh()


## Switches directly to Sell or Buy tab (e.g. when navigating from Fishing quick-equip pill).
func open_tab(tab_name: String) -> void:
	if tab_name == "buy":
		_switch_tab(MarketTab.BUY)
	else:
		_switch_tab(MarketTab.SELL)


func _switch_tab(tab: MarketTab) -> void:
	sfx_requested.emit("ui_click", 1.0)
	_current_tab = tab
	_update_tab_visuals()
	refresh()


func _update_tab_visuals() -> void:
	sell_view.visible = (_current_tab == MarketTab.SELL)
	buy_view.visible = (_current_tab == MarketTab.BUY)
	sell_tab_btn.button_pressed = (_current_tab == MarketTab.SELL)
	buy_tab_btn.button_pressed = (_current_tab == MarketTab.BUY)
	sell_tab_btn.modulate = Color(1, 1, 1, 1) if _current_tab == MarketTab.SELL else Color(0.82, 0.78, 0.72, 1)
	buy_tab_btn.modulate = Color(1, 1, 1, 1) if _current_tab == MarketTab.BUY else Color(0.82, 0.78, 0.72, 1)


## Refreshes daily bonus banner and active tab list.
func refresh() -> void:
	if AppContainer.content_db == null or AppContainer.player_state == null:
		return
	_update_tab_visuals()
	_refresh_daily_bonus_banner()
	if _current_tab == MarketTab.SELL:
		_rebuild_sell_list()
	else:
		_rebuild_buy_list()


func _refresh_daily_bonus_banner() -> void:
	var daily_id: String = AppContainer.get_daily_bonus_species_id()
	var species: Dictionary = AppContainer.content_db.get_fish(daily_id)
	var species_name: String = String(species.get("name", daily_id))
	bonus_icon.texture = _load_texture(FISH_DIR + daily_id + ".png")
	bonus_title.text = "Daily Bonus: %s" % species_name
	bonus_sub.text = "Sells for 2x coins today!"


func _rebuild_sell_list() -> void:
	for child: Node in sell_list.get_children():
		child.queue_free()

	var daily_id: String = AppContainer.get_daily_bonus_species_id()
	var inv: Array[Dictionary] = AppContainer.player_state.inventory
	var unfavorited_count: int = 0
	var unfavorited_value: int = 0
	var visible_rows: int = 0

	for row: Dictionary in inv:
		var qty: int = int(row.get("count", 0))
		if qty <= 0:
			continue
		visible_rows += 1
		var species_id: String = String(row.get("species_id", ""))
		var size_str: String = String(row.get("size", "small"))
		var is_fav: bool = bool(row.get("is_favorite", false))
		var is_tradeable: bool = bool(row.get("is_tradeable", false))
		var unit_price: int = AppContainer.economy_service.calculate_fish_price(species_id, size_str, daily_id)

		if not is_fav:
			unfavorited_count += qty
			unfavorited_value += unit_price * qty

		var card: PanelContainer = _build_sell_card(
			species_id, size_str, qty, unit_price, is_fav, is_tradeable, species_id == daily_id
		)
		sell_list.add_child(card)

	sell_empty_label.visible = (visible_rows == 0)
	sell_all_btn.disabled = (unfavorited_count <= 0)
	if unfavorited_count > 0:
		sell_all_btn.text = "Sell All Unfavorited (%d · +%dc)" % [unfavorited_count, unfavorited_value]
	else:
		sell_all_btn.text = "Sell All Unfavorited (0)"


func _build_sell_card(
	species_id: String,
	size_str: String,
	qty: int,
	unit_price: int,
	is_fav: bool,
	is_tradeable: bool,
	is_daily: bool
) -> PanelContainer:
	var species: Dictionary = AppContainer.content_db.get_fish(species_id)
	var species_name: String = String(species.get("name", species_id))
	var rarity: String = String(species.get("rarity", "common"))

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(is_fav))

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	card.add_child(hbox)

	var icon: TextureRect = TextureRect.new()
	icon.texture = _load_texture(FISH_DIR + species_id + ".png")
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(38, 38)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(icon)

	var info_col: VBoxContainer = VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override("separation", 2)
	hbox.add_child(info_col)

	var title_str: String = species_name
	if is_daily:
		title_str += " [2x]"
	var title_lbl: Label = Label.new()
	title_lbl.text = title_str
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.add_theme_color_override("font_color", Color(0.18, 0.11, 0.06, 1.0))
	title_lbl.clip_text = true
	info_col.add_child(title_lbl)

	var meta_lbl: Label = Label.new()
	meta_lbl.text = "%s · ×%d · %dc ea" % [size_str.capitalize(), qty, unit_price]
	meta_lbl.add_theme_font_size_override("font_size", 11)
	meta_lbl.add_theme_color_override("font_color", RARITY_COLORS.get(rarity, Color(0.35, 0.25, 0.18, 1.0)))
	info_col.add_child(meta_lbl)

	# NFR-ONL-002: Clear mini-tag distinguishing Tradeable vs Offline fish stacks
	var tag_lbl: Label = Label.new()
	tag_lbl.text = "Tradeable" if is_tradeable else "Offline"
	tag_lbl.add_theme_font_size_override("font_size", 11)
	tag_lbl.add_theme_color_override(
		"font_color",
		Color(0.16, 0.48, 0.24, 1.0) if is_tradeable else Color(0.45, 0.36, 0.28, 1.0)
	)
	info_col.add_child(tag_lbl)

	# Favorite toggle button (FR-MKT-005)
	var fav_btn: Button = Button.new()
	fav_btn.custom_minimum_size = Vector2(44, 44)
	fav_btn.tooltip_text = "Favorite (protects from Sell All)"
	var heart_tex: Texture2D = _load_texture(UI_DIR + "icon_heart_fav.png")
	if heart_tex != null:
		fav_btn.icon = heart_tex
		fav_btn.expand_icon = true
		fav_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fav_btn.modulate = Color(1.0, 1.0, 1.0, 1.0) if is_fav else Color(0.55, 0.48, 0.42, 0.55)
	else:
		fav_btn.text = "♥" if is_fav else "♡"
	fav_btn.pressed.connect(func() -> void:
		sfx_requested.emit("ui_click", 1.05)
		AppContainer.toggle_favorite(species_id, size_str, is_tradeable)
	)
	hbox.add_child(fav_btn)

	# Sell 1 button
	var sell_btn: Button = Button.new()
	sell_btn.custom_minimum_size = Vector2(58, 44)
	sell_btn.text = "Sell 1"
	sell_btn.add_theme_font_size_override("font_size", 11)
	if is_fav:
		sell_btn.theme_type_variation = &"DangerButton"
	sell_btn.pressed.connect(func() -> void:
		_on_sell_one_pressed(species_id, species_name, size_str, unit_price, is_fav, is_tradeable)
	)
	hbox.add_child(sell_btn)

	return card


func _on_sell_one_pressed(
	species_id: String,
	species_name: String,
	size_str: String,
	unit_price: int,
	is_fav: bool,
	is_tradeable: bool
) -> void:
	sfx_requested.emit("ui_click", 1.0)
	var trade_filter: int = 1 if is_tradeable else 0
	if is_fav:
		_pending_fav_sell = {
			"species_id": species_id,
			"size": size_str,
			"name": species_name,
			"unit_price": unit_price,
			"tradeable_filter": trade_filter,
		}
		confirm_body_label.text = "%s (%s · %s) is favorited.\nSell 1 for %d coins?" % [
			species_name,
			size_str.capitalize(),
			"Tradeable" if is_tradeable else "Offline",
			unit_price,
		]
		confirm_dialog.visible = true
		return

	var earned: int = AppContainer.sell_fish(species_id, size_str, 1, false, trade_filter)
	if earned > 0:
		EventBus.toast_requested.emit("Sold %s (+%dc)" % [species_name, earned], "coin")


func _on_confirm_cancel() -> void:
	sfx_requested.emit("ui_click", 0.95)
	_pending_fav_sell = {}
	confirm_dialog.visible = false


func _on_confirm_sell() -> void:
	confirm_dialog.visible = false
	if _pending_fav_sell.is_empty():
		return
	var sid: String = String(_pending_fav_sell.get("species_id", ""))
	var sz: String = String(_pending_fav_sell.get("size", "small"))
	var nm: String = String(_pending_fav_sell.get("name", sid))
	var tf: int = int(_pending_fav_sell.get("tradeable_filter", -1))
	_pending_fav_sell = {}
	var earned: int = AppContainer.sell_fish(sid, sz, 1, true, tf)
	if earned > 0:
		EventBus.toast_requested.emit("Sold %s (+%dc)" % [nm, earned], "coin")


func _on_sell_all_pressed() -> void:
	sfx_requested.emit("ui_click", 1.0)
	var summary: Dictionary = AppContainer.sell_all()
	var count: int = int(summary.get("fish_sold", 0))
	var earned: int = int(summary.get("coins_earned", 0))
	if count > 0:
		EventBus.toast_requested.emit("Sold %d fish (+%dc)!" % [count, earned], "coin")


func _rebuild_buy_list() -> void:
	for child: Node in buy_list.get_children():
		child.queue_free()

	_add_section_header("POLES")
	for item: Dictionary in _collect_market_entries("pole"):
		buy_list.add_child(_build_shop_card("pole", item))

	_add_section_header("BAIT")
	for item: Dictionary in _collect_market_entries("bait"):
		buy_list.add_child(_build_shop_card("bait", item))

	_add_section_header("BOBBERS")
	for item: Dictionary in _collect_market_entries("bobber"):
		buy_list.add_child(_build_shop_card("bobber", item))


## Uses centralized ContentDB.get_market_items() for purchasable items (strictly excluding
## achievement-exclusive items per FR-ACH-003), plus owned starter gear so players can re-equip it.
func _collect_market_entries(item_type: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var all_of_type: Array[Dictionary] = []
	match item_type:
		"pole":
			all_of_type = AppContainer.content_db.get_all_poles()
		"bobber":
			all_of_type = AppContainer.content_db.get_all_bobbers()
	for starter: Dictionary in all_of_type:
		if bool(starter.get("is_starter", false)) and not bool(starter.get("is_achievement_exclusive", false)):
			if AppContainer.player_state.has_item(item_type, String(starter.get("id", ""))):
				entries.append(starter)
	for m_item: Dictionary in AppContainer.content_db.get_market_items(item_type):
		entries.append(m_item)
	return entries


func _add_section_header(title: String) -> void:
	var lbl: Label = Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.86, 0.62, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.18, 0.11, 0.06, 1.0))
	lbl.add_theme_constant_override("outline_size", 2)
	buy_list.add_child(lbl)


func _build_shop_card(item_type: String, item: Dictionary) -> PanelContainer:
	var item_id: String = String(item.get("id", ""))
	var item_name: String = String(item.get("name", item_id))
	var price: int = int(item.get("price", 0))
	var unlock_level: int = int(item.get("unlock_level", 1))
	var ps: PlayerState = AppContainer.player_state
	var is_consumable: bool = (item_type == "bait")
	var slot_key: String = "%s_id" % item_type
	var equipped_id: String = String(ps.equipped_loadout.get(slot_key, ""))
	var is_equipped: bool = (equipped_id == item_id)
	var is_owned: bool = ps.has_item(item_type, item_id)
	var qty: int = ps.get_item_quantity(item_type, item_id) if is_consumable else (1 if is_owned else 0)

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(is_equipped))

	var outer_v: VBoxContainer = VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 4)
	card.add_child(outer_v)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	outer_v.add_child(hbox)

	var icon: TextureRect = TextureRect.new()
	icon.texture = _load_texture(ITEM_DIR + item_id + ".png")
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(36, 36)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(icon)

	var info_col: VBoxContainer = VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override("separation", 1)
	hbox.add_child(info_col)

	var title_lbl: Label = Label.new()
	title_lbl.text = "%s ×%d" % [item_name, qty] if (is_consumable and qty > 0) else item_name
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.add_theme_color_override("font_color", Color(0.18, 0.11, 0.06, 1.0))
	title_lbl.clip_text = true
	info_col.add_child(title_lbl)

	var stat_lbl: Label = Label.new()
	stat_lbl.text = _format_item_stats(item_type, item)
	stat_lbl.add_theme_font_size_override("font_size", 11)
	stat_lbl.add_theme_color_override("font_color", Color(0.24, 0.44, 0.22, 1.0))
	stat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_col.add_child(stat_lbl)

	var btn_col: VBoxContainer = VBoxContainer.new()
	btn_col.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_col.add_theme_constant_override("separation", 4)
	hbox.add_child(btn_col)

	if is_consumable:
		var buy_row: HBoxContainer = HBoxContainer.new()
		buy_row.add_theme_constant_override("separation", 4)
		btn_col.add_child(buy_row)

		var buy_btn: Button = Button.new()
		buy_btn.custom_minimum_size = Vector2(58, 44)
		buy_btn.text = "×1\n%dc" % price
		buy_btn.disabled = (ps.coins < price)
		buy_btn.theme_type_variation = &"PrimaryButton"
		buy_btn.add_theme_font_size_override("font_size", 11)
		buy_btn.pressed.connect(func() -> void:
			_on_buy_pressed(item_type, item_id, item_name, 1)
		)
		buy_row.add_child(buy_btn)

		var price_5: int = price * 5
		var buy5_btn: Button = Button.new()
		buy5_btn.custom_minimum_size = Vector2(58, 44)
		buy5_btn.text = "×5\n%dc" % price_5
		buy5_btn.disabled = (ps.coins < price_5)
		buy5_btn.theme_type_variation = &"PrimaryButton"
		buy5_btn.add_theme_font_size_override("font_size", 11)
		buy5_btn.pressed.connect(func() -> void:
			_on_buy_pressed(item_type, item_id, item_name, 5)
		)
		buy_row.add_child(buy5_btn)

		if qty > 0:
			var eq_btn: Button = Button.new()
			eq_btn.custom_minimum_size = Vector2(120, 44)
			eq_btn.text = "Equipped" if is_equipped else "Equip"
			eq_btn.disabled = is_equipped
			eq_btn.add_theme_font_size_override("font_size", 11)
			eq_btn.pressed.connect(func() -> void:
				sfx_requested.emit("ui_click", 1.05)
				AppContainer.equip_item(slot_key, item_id)
			)
			btn_col.add_child(eq_btn)
	else:
		var act_btn: Button = Button.new()
		act_btn.custom_minimum_size = Vector2(76, 44)
		act_btn.add_theme_font_size_override("font_size", 11)
		if is_equipped:
			act_btn.text = "Equipped"
			act_btn.disabled = true
		elif is_owned:
			act_btn.text = "Equip"
			act_btn.pressed.connect(func() -> void:
				sfx_requested.emit("ui_click", 1.05)
				AppContainer.equip_item(slot_key, item_id)
			)
		elif ps.level < unlock_level:
			act_btn.text = "Lv %d" % unlock_level
			act_btn.disabled = true
		else:
			act_btn.text = "%dc" % price
			act_btn.disabled = (ps.coins < price)
			act_btn.theme_type_variation = &"PrimaryButton"
			act_btn.pressed.connect(func() -> void:
				_on_buy_pressed(item_type, item_id, item_name, 1)
			)
		btn_col.add_child(act_btn)

	return card


func _on_buy_pressed(item_type: String, item_id: String, item_name: String, quantity: int = 1) -> void:
	sfx_requested.emit("ui_click", 1.0)
	var res: Dictionary = AppContainer.buy_item(item_type, item_id, quantity)
	if bool(res.get("ok", false)):
		var msg: String = "Bought %s ×%d!" % [item_name, quantity] if quantity > 1 else "Bought %s!" % item_name
		EventBus.toast_requested.emit(msg, "info")
		if item_type != "bait":
			AppContainer.equip_item("%s_id" % item_type, item_id)
		elif String(AppContainer.player_state.equipped_loadout.get("bait_id", "")) == "":
			AppContainer.equip_item("bait_id", item_id)
	else:
		EventBus.toast_requested.emit("Cannot buy: %s" % String(res.get("error", "error")).replace("_", " "), "warn")


func _format_item_stats(item_type: String, item: Dictionary) -> String:
	var parts: Array[String] = []
	if item_type == "pole":
		var bar_pct: int = int(round((float(item.get("catch_bar_size", 1.0)) - 1.0) * 100.0))
		var luck_pct: int = int(round(float(item.get("rarity_luck", 0.0)) * 100.0))
		var ctrl_pct: int = int(round(float(item.get("control", 0.0)) * 100.0))
		if bar_pct > 0:
			parts.append("Bar +%d%%" % bar_pct)
		if ctrl_pct > 0:
			parts.append("Ctrl +%d%%" % ctrl_pct)
		if luck_pct > 0:
			parts.append("Luck +%d%%" % luck_pct)
		if parts.is_empty():
			parts.append("Starter rod")
	else:
		var bite_pct: int = int(round((float(item.get("bite_speed_mult", 1.0)) - 1.0) * 100.0))
		var drain_pct: int = int(round(float(item.get("drain_reduction", 0.0)) * 100.0))
		var rb: Dictionary = item.get("rarity_bonus", {}) if item.get("rarity_bonus", {}) is Dictionary else {}
		var rare_pct: int = int(round(float(rb.get("rare", 0.0)) * 100.0))
		if bite_pct > 0:
			parts.append("Bite +%d%%" % bite_pct)
		if rare_pct > 0:
			parts.append("Rare +%d%%" % rare_pct)
		if drain_pct > 0:
			parts.append("Drain -%d%%" % drain_pct)
		if parts.is_empty():
			parts.append("Standard float")
	return " · ".join(parts)


func _make_card_style(highlight: bool) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	sb.bg_color = Color(0.99, 0.94, 0.80, 1.0) if highlight else Color(0.957, 0.894, 0.757, 1.0)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 3
	sb.border_color = Color(0.88, 0.62, 0.16, 1.0) if highlight else Color(0.451, 0.278, 0.165, 1.0)
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.anti_aliasing = false
	return sb


func _on_state_updated() -> void:
	if visible:
		refresh()


func _load_texture(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
