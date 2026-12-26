class_name CommunityScene
extends Control
## Phase 2 Community & Monetization view (FR-COM-001..006, FR-AGE-005, NFR-ONL-002).
## Covers account linking, friends & daily gifts, tradeable-only fish trading with
## two-step confirmation, global/friends leaderboards, and age-gated rewarded ads.

signal sfx_requested(sfx_name: String, pitch_scale: float)

const AVATAR_DIR: String = "res://assets/art/avatars/"
const FISH_DIR: String = "res://assets/art/fish/"
const UI_DIR: String = "res://assets/art/ui/"
const ITEM_DIR: String = "res://assets/art/items/"

const RARITY_COLORS: Dictionary = {
	"common": Color(0.55, 0.50, 0.42, 1.0),
	"rare": Color(0.24, 0.53, 0.85, 1.0),
	"legendary": Color(0.88, 0.62, 0.14, 1.0),
}

enum CommunityTab {
	FRIENDS,
	TRADE,
	RANKS,
	BONUS,
}

var _current_tab: CommunityTab = CommunityTab.FRIENDS
var _rank_scope: String = "global"
var _rank_metric: String = "level"
var _pending_trade_confirm: Dictionary = {}
var _pending_ad_reward: String = ""

var _trade_friend_ids: Array[String] = []
var _trade_offer_items: Array[Dictionary] = []
var _trade_request_species_ids: Array[String] = []
const SIZE_OPTIONS: Array[String] = ["small", "medium", "large"]

var _is_linking: bool = false

# Account banner
@onready var unlink_card: PanelContainer = $MainVBox/AccountUnlinkedCard
@onready var link_name_input: LineEdit = $MainVBox/AccountUnlinkedCard/VBox/LinkRow/LinkNameInput
@onready var link_btn: Button = $MainVBox/AccountUnlinkedCard/VBox/LinkRow/LinkBtn
@onready var link_email_input: LineEdit = $MainVBox/AccountUnlinkedCard/VBox/CredsRow/LinkEmailInput
@onready var link_password_input: LineEdit = $MainVBox/AccountUnlinkedCard/VBox/CredsRow/LinkPasswordInput

@onready var linked_card: PanelContainer = $MainVBox/AccountLinkedCard
@onready var friend_code_label: Label = $MainVBox/AccountLinkedCard/Row/CodeCol/FriendCodeLabel
@onready var mode_badge_label: Label = $MainVBox/AccountLinkedCard/Row/CodeCol/ModeBadgeLabel
@onready var copy_code_btn: Button = $MainVBox/AccountLinkedCard/Row/CopyCodeBtn

# Sub-tabs
@onready var friends_tab_btn: Button = $MainVBox/TabBar/FriendsTabBtn
@onready var trade_tab_btn: Button = $MainVBox/TabBar/TradeTabBtn
@onready var ranks_tab_btn: Button = $MainVBox/TabBar/RanksTabBtn
@onready var bonus_tab_btn: Button = $MainVBox/TabBar/BonusTabBtn

# Tab views
@onready var friends_view: VBoxContainer = $MainVBox/FriendsView
@onready var add_code_input: LineEdit = $MainVBox/FriendsView/AddFriendRow/AddCodeInput
@onready var add_friend_btn: Button = $MainVBox/FriendsView/AddFriendRow/AddFriendBtn
@onready var friends_list: VBoxContainer = $MainVBox/FriendsView/FriendsScroll/FriendsList

@onready var trade_view: VBoxContainer = $MainVBox/TradeView
@onready var trade_cap_label: Label = $MainVBox/TradeView/TradeCapPill/TradeCapLabel
@onready var trade_friend_opt: OptionButton = $MainVBox/TradeView/TradeScroll/TradeContent/ProposeCard/ProposeVBox/FriendOpt
@onready var trade_offer_opt: OptionButton = $MainVBox/TradeView/TradeScroll/TradeContent/ProposeCard/ProposeVBox/OfferOpt
@onready var trade_no_fish_label: Label = $MainVBox/TradeView/TradeScroll/TradeContent/ProposeCard/ProposeVBox/NoTradeFishLabel
@onready var trade_req_species_opt: OptionButton = $MainVBox/TradeView/TradeScroll/TradeContent/ProposeCard/ProposeVBox/ReqRow/ReqSpeciesOpt
@onready var trade_req_size_opt: OptionButton = $MainVBox/TradeView/TradeScroll/TradeContent/ProposeCard/ProposeVBox/ReqRow/ReqSizeOpt
@onready var propose_btn: Button = $MainVBox/TradeView/TradeScroll/TradeContent/ProposeCard/ProposeVBox/ProposeBtn
@onready var trades_list: VBoxContainer = $MainVBox/TradeView/TradeScroll/TradeContent/TradesList

@onready var ranks_view: VBoxContainer = $MainVBox/RanksView
@onready var scope_global_btn: Button = $MainVBox/RanksView/ScopeRow/ScopeGlobalBtn
@onready var scope_friends_btn: Button = $MainVBox/RanksView/ScopeRow/ScopeFriendsBtn
@onready var metric_opt: OptionButton = $MainVBox/RanksView/MetricOpt
@onready var ranks_list: VBoxContainer = $MainVBox/RanksView/RanksScroll/RanksList

@onready var bonus_view: VBoxContainer = $MainVBox/BonusView
@onready var age_status_label: Label = $MainVBox/BonusView/AgeStatusPill/AgeStatusLabel
@onready var ad_coins_btn: Button = $MainVBox/BonusView/AdCoinsCard/Row/AdCoinsBtn
@onready var ad_bait_btn: Button = $MainVBox/BonusView/AdBaitCard/Row/AdBaitBtn

# Modals
@onready var trade_confirm_modal: ColorRect = $TradeConfirmModal
@onready var confirm_give_icon: TextureRect = $TradeConfirmModal/Card/VBox/SidesRow/GiveCol/GiveIcon
@onready var confirm_give_name: Label = $TradeConfirmModal/Card/VBox/SidesRow/GiveCol/GiveName
@onready var confirm_give_meta: Label = $TradeConfirmModal/Card/VBox/SidesRow/GiveCol/GiveMeta
@onready var confirm_get_icon: TextureRect = $TradeConfirmModal/Card/VBox/SidesRow/GetCol/GetIcon
@onready var confirm_get_name: Label = $TradeConfirmModal/Card/VBox/SidesRow/GetCol/GetName
@onready var confirm_get_meta: Label = $TradeConfirmModal/Card/VBox/SidesRow/GetCol/GetMeta
@onready var confirm_trade_cancel_btn: Button = $TradeConfirmModal/Card/VBox/BtnRow/CancelBtn
@onready var confirm_trade_ok_btn: Button = $TradeConfirmModal/Card/VBox/BtnRow/AcceptBtn

@onready var ad_preview_modal: ColorRect = $AdPreviewModal
@onready var ad_preview_body: Label = $AdPreviewModal/Card/VBox/Body
@onready var ad_cancel_btn: Button = $AdPreviewModal/Card/VBox/BtnRow/CancelBtn
@onready var ad_claim_btn: Button = $AdPreviewModal/Card/VBox/BtnRow/ClaimBtn


func _ready() -> void:
	_setup_static_options()
	_connect_signals()
	_apply_ads_visibility()
	refresh()


func _setup_static_options() -> void:
	trade_req_size_opt.clear()
	for sz: String in SIZE_OPTIONS:
		trade_req_size_opt.add_item(sz.capitalize())

	metric_opt.clear()
	metric_opt.add_item("Metric: Level")
	metric_opt.add_item("Metric: Fishdex %")
	metric_opt.add_item("Metric: Fishing Score")
	metric_opt.select(0)


func _connect_signals() -> void:
	link_btn.pressed.connect(_on_link_account_pressed)
	copy_code_btn.pressed.connect(_on_copy_code_pressed)

	friends_tab_btn.pressed.connect(func() -> void: _switch_tab(CommunityTab.FRIENDS))
	trade_tab_btn.pressed.connect(func() -> void: _switch_tab(CommunityTab.TRADE))
	ranks_tab_btn.pressed.connect(func() -> void: _switch_tab(CommunityTab.RANKS))
	bonus_tab_btn.pressed.connect(func() -> void: _switch_tab(CommunityTab.BONUS))

	add_friend_btn.pressed.connect(_on_add_friend_pressed)
	propose_btn.pressed.connect(_on_propose_trade_pressed)

	scope_global_btn.pressed.connect(func() -> void:
		sfx_requested.emit("ui_click", 1.0)
		_rank_scope = "global"
		_refresh_ranks_tab()
	)
	scope_friends_btn.pressed.connect(func() -> void:
		sfx_requested.emit("ui_click", 1.0)
		_rank_scope = "friends"
		_refresh_ranks_tab()
	)
	metric_opt.item_selected.connect(func(idx: int) -> void:
		sfx_requested.emit("ui_click", 1.0)
		match idx:
			1:
				_rank_metric = "collection_pct"
			2:
				_rank_metric = "fishing_score"
			_:
				_rank_metric = "level"
		_refresh_ranks_tab()
	)

	ad_coins_btn.pressed.connect(func() -> void: _open_ad_preview("coins"))
	ad_bait_btn.pressed.connect(func() -> void: _open_ad_preview("bait"))

	confirm_trade_cancel_btn.pressed.connect(func() -> void:
		sfx_requested.emit("ui_click", 0.95)
		_pending_trade_confirm = {}
		trade_confirm_modal.visible = false
	)
	confirm_trade_ok_btn.pressed.connect(_on_confirm_accept_trade)

	ad_cancel_btn.pressed.connect(func() -> void:
		sfx_requested.emit("ui_click", 0.95)
		_pending_ad_reward = ""
		ad_preview_modal.visible = false
	)
	ad_claim_btn.pressed.connect(_on_claim_ad_reward)

	EventBus.account_linked.connect(func(_id: String, _code: String) -> void: _on_state_updated())
	EventBus.friends_updated.connect(_on_state_updated)
	EventBus.gifts_updated.connect(_on_state_updated)
	EventBus.trades_updated.connect(_on_state_updated)
	EventBus.inventory_changed.connect(_on_state_updated)


func _on_state_updated() -> void:
	if visible:
		refresh()


func _switch_tab(tab: CommunityTab) -> void:
	if tab == CommunityTab.BONUS and not AppContainer.is_ads_enabled():
		tab = CommunityTab.FRIENDS
	sfx_requested.emit("ui_click", 1.0)
	_current_tab = tab
	refresh()


func _apply_ads_visibility() -> void:
	var ads_on: bool = AppContainer.is_ads_enabled()
	bonus_tab_btn.visible = ads_on
	if not ads_on:
		bonus_view.visible = false
		ad_preview_modal.visible = false
		if _current_tab == CommunityTab.BONUS:
			_current_tab = CommunityTab.FRIENDS


func refresh() -> void:
	if AppContainer.player_state == null or AppContainer.content_db == null:
		return
	_apply_ads_visibility()
	_refresh_account_banner()
	_update_tab_visuals()

	match _current_tab:
		CommunityTab.FRIENDS:
			_refresh_friends_tab()
		CommunityTab.TRADE:
			_refresh_trade_tab()
		CommunityTab.RANKS:
			_refresh_ranks_tab()
		CommunityTab.BONUS:
			if AppContainer.is_ads_enabled():
				_refresh_bonus_tab()


func _refresh_account_banner() -> void:
	var ps: PlayerState = AppContainer.player_state
	unlink_card.visible = not ps.account_linked
	linked_card.visible = ps.account_linked
	if not ps.account_linked:
		if link_name_input.text.strip_edges() == "":
			link_name_input.text = ps.display_name
	else:
		friend_code_label.text = "Code: %s" % ps.friend_code
		var is_mock: bool = (AppContainer.online_service != null and AppContainer.online_service.is_mock())
		mode_badge_label.text = "Mode: Offline Mock" if is_mock else "Mode: Supabase Live"


func _update_tab_visuals() -> void:
	var ads_on: bool = AppContainer.is_ads_enabled()
	friends_view.visible = (_current_tab == CommunityTab.FRIENDS)
	trade_view.visible = (_current_tab == CommunityTab.TRADE)
	ranks_view.visible = (_current_tab == CommunityTab.RANKS)
	bonus_view.visible = (ads_on and _current_tab == CommunityTab.BONUS)

	var pairs: Array = [
		[friends_tab_btn, CommunityTab.FRIENDS],
		[trade_tab_btn, CommunityTab.TRADE],
		[ranks_tab_btn, CommunityTab.RANKS],
		[bonus_tab_btn, CommunityTab.BONUS],
	]
	for p: Array in pairs:
		var btn: Button = p[0] as Button
		var active: bool = (_current_tab == int(p[1]))
		btn.button_pressed = active
		btn.modulate = Color(1, 1, 1, 1) if active else Color(0.80, 0.75, 0.68, 1)


func _on_link_account_pressed() -> void:
	if _is_linking:
		return
	_is_linking = true
	link_btn.disabled = true
	link_btn.text = "Linking..."
	sfx_requested.emit("ui_click", 1.05)

	var name_val: String = link_name_input.text.strip_edges()
	var email_val: String = link_email_input.text.strip_edges()
	var password_val: String = link_password_input.text

	var res: Dictionary = await AppContainer.link_account_async(name_val, email_val, password_val)

	link_btn.disabled = false
	link_btn.text = "Link Account"
	_is_linking = false

	if bool(res.get("ok", false)):
		link_password_input.text = ""
		var is_mock: bool = (AppContainer.online_service != null and AppContainer.online_service.is_mock())
		var mode_tag: String = "Offline Mock" if is_mock else "Supabase Live"
		EventBus.toast_requested.emit(
			"Linked (%s)! Code: %s" % [mode_tag, String(res.get("friend_code", ""))],
			"achievement"
		)
		refresh()
	else:
		var err_raw: String = String(res.get("error", "error"))
		var msg: String = ""
		match err_raw:
			"email_confirmation_required":
				msg = "Please verify your email to finish sign-in."
			"password_required":
				msg = "Please enter a password for email sign-in."
			"age_verification_required":
				msg = "13+ age verification is required to link an account."
			_:
				if err_raw.begins_with("network_error"):
					msg = "Network error. Please check your connection and try again."
				else:
					msg = "Could not link: %s" % err_raw.replace("_", " ")
		EventBus.toast_requested.emit(msg, "warn")


func _on_copy_code_pressed() -> void:
	sfx_requested.emit("ui_click", 1.0)
	var code: String = AppContainer.player_state.friend_code
	DisplayServer.clipboard_set(code)
	EventBus.toast_requested.emit("Copied %s!" % code, "info")


# ---------------------------------------------------------------------------
# Tab 1: Friends & Gifts
# ---------------------------------------------------------------------------
func _refresh_friends_tab() -> void:
	for child: Node in friends_list.get_children():
		child.queue_free()

	# Incoming Gifts Inbox
	var gifts: Array[Dictionary] = AppContainer.get_gifts()
	var unclaimed: Array[Dictionary] = []
	for g: Dictionary in gifts:
		if String(g.get("direction", "")) == "incoming" and not bool(g.get("claimed", false)):
			unclaimed.append(g)

	if not unclaimed.is_empty():
		friends_list.add_child(_make_section_label("GIFTS INBOX (%d)" % unclaimed.size()))
		for g: Dictionary in unclaimed:
			friends_list.add_child(_build_gift_card(g))

	# Friends List
	var friends: Array[Dictionary] = AppContainer.get_friends()
	friends_list.add_child(_make_section_label("FRIENDS (%d)" % friends.size()))
	if friends.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "Add a friend using their code above!"
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", Color(0.92, 0.86, 0.72, 1.0))
		friends_list.add_child(empty_lbl)
		return

	for f: Dictionary in friends:
		friends_list.add_child(_build_friend_card(f))


func _build_gift_card(g: Dictionary) -> PanelContainer:
	var gift_id: String = String(g.get("gift_id", ""))
	var sender_name: String = String(g.get("friend_name", "Friend"))
	var gtype: String = String(g.get("gift_type", "coins"))
	var amount: int = int(g.get("amount", 0))
	var gitem: String = String(g.get("gift_item_id", ""))
	var reward_txt: String = "%d Coins" % amount if gtype == "coins" else "%d× %s" % [amount, gitem.replace("bait_", "").capitalize()]

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(true))

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var icon: TextureRect = TextureRect.new()
	var icon_path: String = (UI_DIR + "icon_coin.png") if gtype == "coins" else (ITEM_DIR + gitem + ".png")
	icon.texture = _load_texture(icon_path)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(32, 32)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)

	var info_v: VBoxContainer = VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info_v)

	var t_lbl: Label = Label.new()
	t_lbl.text = "Gift from %s" % sender_name
	t_lbl.add_theme_font_size_override("font_size", 12)
	t_lbl.add_theme_color_override("font_color", Color(0.18, 0.11, 0.06, 1.0))
	info_v.add_child(t_lbl)

	var r_lbl: Label = Label.new()
	r_lbl.text = reward_txt
	r_lbl.add_theme_font_size_override("font_size", 11)
	r_lbl.add_theme_color_override("font_color", Color(0.24, 0.46, 0.20, 1.0))
	info_v.add_child(r_lbl)

	var claim_btn: Button = Button.new()
	claim_btn.custom_minimum_size = Vector2(74, 44)
	claim_btn.text = "Claim"
	claim_btn.theme_type_variation = &"PrimaryButton"
	claim_btn.add_theme_font_size_override("font_size", 11)
	claim_btn.pressed.connect(func() -> void:
		sfx_requested.emit("ui_click", 1.1)
		var res: Dictionary = AppContainer.claim_gift(gift_id)
		if bool(res.get("ok", false)):
			EventBus.toast_requested.emit("Claimed %s!" % reward_txt, "coin")
		else:
			EventBus.toast_requested.emit("Already claimed", "warn")
	)
	row.add_child(claim_btn)
	return card


func _build_friend_card(f: Dictionary) -> PanelContainer:
	var f_id: String = String(f.get("friend_id", ""))
	var f_name: String = String(f.get("display_name", f_id))
	var animal_id: String = String(f.get("animal_id", "animal_cat"))
	var rel_lvl: int = int(f.get("relationship_level", 1))
	var rel_xp: int = int(f.get("relationship_xp", 0)) % 100

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(false))

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var av: TextureRect = TextureRect.new()
	av.texture = _load_texture(AVATAR_DIR + animal_id + ".png")
	av.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	av.custom_minimum_size = Vector2(44, 44)
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(av)

	var info_v: VBoxContainer = VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.add_theme_constant_override("separation", 3)
	row.add_child(info_v)

	var name_lbl: Label = Label.new()
	name_lbl.text = "%s · Bond Lv %d" % [f_name, rel_lvl]
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", Color(0.18, 0.11, 0.06, 1.0))
	name_lbl.clip_text = true
	info_v.add_child(name_lbl)

	var bar: ProgressBar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 10)
	bar.max_value = 100.0
	bar.value = float(rel_xp)
	bar.show_percentage = false
	info_v.add_child(bar)

	var gift_btn: Button = Button.new()
	gift_btn.custom_minimum_size = Vector2(78, 44)
	gift_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gift_btn.text = "Send\n10c Gift"
	gift_btn.add_theme_font_size_override("font_size", 11)
	gift_btn.pressed.connect(func() -> void:
		sfx_requested.emit("ui_click", 1.05)
		var res: Dictionary = AppContainer.send_gift(f_id, "coins", "", 10)
		if bool(res.get("ok", false)):
			EventBus.toast_requested.emit("Gift sent to %s! (+Bond XP)" % f_name, "info")
		elif String(res.get("error", "")) == "daily_gift_limit_reached":
			EventBus.toast_requested.emit("Already gifted %s today" % f_name, "warn")
		else:
			EventBus.toast_requested.emit("Could not send gift", "warn")
	)
	row.add_child(gift_btn)
	return card


func _on_add_friend_pressed() -> void:
	sfx_requested.emit("ui_click", 1.0)
	var code: String = add_code_input.text.strip_edges()
	var res: Dictionary = AppContainer.add_friend_by_code(code)
	if bool(res.get("ok", false)):
		add_code_input.text = ""
		var added: Dictionary = res.get("friend", {})
		EventBus.toast_requested.emit("Added %s!" % String(added.get("display_name", "Friend")), "achievement")
	else:
		var err: String = String(res.get("error", "error")).replace("_", " ")
		EventBus.toast_requested.emit("Failed: %s" % err, "warn")


# ---------------------------------------------------------------------------
# Tab 2: Fish Trading (FR-COM-004, FR-COM-006, NFR-ONL-002)
# ---------------------------------------------------------------------------
func _refresh_trade_tab() -> void:
	var status: Dictionary = AppContainer.get_daily_trade_status()
	trade_cap_label.text = "Trades Today: %d / %d" % [int(status.get("used", 0)), int(status.get("cap", 5))]

	# Friends dropdown
	trade_friend_opt.clear()
	_trade_friend_ids.clear()
	for f: Dictionary in AppContainer.get_friends():
		_trade_friend_ids.append(String(f.get("friend_id", "")))
		trade_friend_opt.add_item(String(f.get("display_name", "Friend")))

	# Tradeable-only offer dropdown (NFR-ONL-002)
	trade_offer_opt.clear()
	_trade_offer_items.clear()
	for row: Dictionary in AppContainer.player_state.inventory:
		if not bool(row.get("is_tradeable", false)):
			continue
		var qty: int = int(row.get("count", 0))
		if qty <= 0:
			continue
		var sid: String = String(row.get("species_id", ""))
		var sz: String = String(row.get("size", "small"))
		var sdef: Dictionary = AppContainer.content_db.get_fish(sid)
		_trade_offer_items.append({ "species_id": sid, "size": sz })
		trade_offer_opt.add_item("%s (%s) ×%d" % [String(sdef.get("name", sid)), sz.capitalize(), qty])

	var has_tradeable: bool = not _trade_offer_items.is_empty()
	trade_offer_opt.visible = has_tradeable
	trade_no_fish_label.visible = not has_tradeable

	# Requested species dropdown
	if _trade_request_species_ids.is_empty():
		trade_req_species_opt.clear()
		for sp: Dictionary in AppContainer.content_db.get_all_fish():
			var sid: String = String(sp.get("id", ""))
			_trade_request_species_ids.append(sid)
			trade_req_species_opt.add_item(String(sp.get("name", sid)))

	propose_btn.disabled = (
		not AppContainer.player_state.account_linked
		or not has_tradeable
		or _trade_friend_ids.is_empty()
		or int(status.get("remaining", 0)) <= 0
	)

	# Pending Trades list
	for child: Node in trades_list.get_children():
		child.queue_free()

	var trades: Array[Dictionary] = AppContainer.get_trades()
	var pending_trades: Array[Dictionary] = []
	for t: Dictionary in trades:
		if String(t.get("status", "")) == "pending":
			pending_trades.append(t)

	trades_list.add_child(_make_section_label("PENDING TRADES (%d)" % pending_trades.size()))
	if pending_trades.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "No pending trades right now."
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", Color(0.92, 0.86, 0.72, 1.0))
		trades_list.add_child(empty_lbl)
		return

	for t: Dictionary in pending_trades:
		trades_list.add_child(_build_trade_card(t))


func _build_trade_card(t: Dictionary) -> PanelContainer:
	var trade_id: String = String(t.get("trade_id", ""))
	var direction: String = String(t.get("direction", "incoming"))
	var friend_name: String = String(t.get("friend_name", "Friend"))
	var offer_sp: String = String(t.get("offer_species_id", ""))
	var offer_sz: String = String(t.get("offer_size", "small"))
	var req_sp: String = String(t.get("request_species_id", ""))
	var req_sz: String = String(t.get("request_size", "small"))

	var give_sp: String = req_sp if direction == "incoming" else offer_sp
	var give_sz: String = req_sz if direction == "incoming" else offer_sz
	var get_sp: String = offer_sp if direction == "incoming" else req_sp
	var get_sz: String = offer_sz if direction == "incoming" else req_sz

	var give_def: Dictionary = AppContainer.content_db.get_fish(give_sp)
	var get_def: Dictionary = AppContainer.content_db.get_fish(get_sp)

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(direction == "incoming"))

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	var head: Label = Label.new()
	head.text = ("From %s" if direction == "incoming" else "To %s (Waiting)") % friend_name
	head.add_theme_font_size_override("font_size", 12)
	head.add_theme_color_override("font_color", Color(0.18, 0.11, 0.06, 1.0))
	vbox.add_child(head)

	var swap_row: HBoxContainer = HBoxContainer.new()
	swap_row.add_theme_constant_override("separation", 6)
	vbox.add_child(swap_row)

	var give_lbl: Label = Label.new()
	give_lbl.text = "You give:\n%s (%s)" % [String(give_def.get("name", give_sp)), give_sz.capitalize()]
	give_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	give_lbl.add_theme_font_size_override("font_size", 11)
	give_lbl.add_theme_color_override("font_color", Color(0.55, 0.22, 0.14, 1.0))
	swap_row.add_child(give_lbl)

	var arrow_lbl: Label = Label.new()
	arrow_lbl.text = "⇄"
	arrow_lbl.add_theme_font_size_override("font_size", 16)
	swap_row.add_child(arrow_lbl)

	var get_lbl: Label = Label.new()
	get_lbl.text = "You get:\n%s (%s)" % [String(get_def.get("name", get_sp)), get_sz.capitalize()]
	get_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	get_lbl.add_theme_font_size_override("font_size", 11)
	get_lbl.add_theme_color_override("font_color", Color(0.18, 0.44, 0.18, 1.0))
	swap_row.add_child(get_lbl)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	vbox.add_child(btn_row)

	if direction == "incoming":
		var review_btn: Button = Button.new()
		review_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		review_btn.custom_minimum_size = Vector2(0, 44)
		review_btn.text = "Review / Accept"
		review_btn.theme_type_variation = &"PrimaryButton"
		review_btn.add_theme_font_size_override("font_size", 11)
		review_btn.pressed.connect(func() -> void:
			sfx_requested.emit("ui_click", 1.0)
			_open_trade_confirm(t, give_sp, give_sz, get_sp, get_sz)
		)
		btn_row.add_child(review_btn)

	var cancel_btn: Button = Button.new()
	cancel_btn.custom_minimum_size = Vector2(78, 44)
	cancel_btn.text = "Cancel"
	cancel_btn.add_theme_font_size_override("font_size", 11)
	cancel_btn.pressed.connect(func() -> void:
		sfx_requested.emit("ui_click", 0.95)
		AppContainer.cancel_trade(trade_id)
		EventBus.toast_requested.emit("Trade cancelled", "info")
	)
	btn_row.add_child(cancel_btn)

	return card


func _on_propose_trade_pressed() -> void:
	sfx_requested.emit("ui_click", 1.05)
	if _trade_friend_ids.is_empty() or _trade_offer_items.is_empty():
		return
	var friend_id: String = _trade_friend_ids[clampi(trade_friend_opt.selected, 0, _trade_friend_ids.size() - 1)]
	var offer: Dictionary = _trade_offer_items[clampi(trade_offer_opt.selected, 0, _trade_offer_items.size() - 1)]
	var req_sp: String = _trade_request_species_ids[clampi(trade_req_species_opt.selected, 0, _trade_request_species_ids.size() - 1)]
	var req_sz: String = SIZE_OPTIONS[clampi(trade_req_size_opt.selected, 0, SIZE_OPTIONS.size() - 1)]

	var res: Dictionary = AppContainer.propose_trade(
		friend_id,
		String(offer["species_id"]),
		String(offer["size"]),
		req_sp,
		req_sz
	)
	if bool(res.get("ok", false)):
		EventBus.toast_requested.emit("Trade proposed!", "info")
	else:
		EventBus.toast_requested.emit("Cannot propose: %s" % String(res.get("error", "error")).replace("_", " "), "warn")


func _open_trade_confirm(
	trade: Dictionary,
	give_sp: String,
	give_sz: String,
	get_sp: String,
	get_sz: String
) -> void:
	# FR-COM-004: Two-step confirmation showing BOTH fish sprites, names, rarity, and size.
	_pending_trade_confirm = trade
	var give_def: Dictionary = AppContainer.content_db.get_fish(give_sp)
	var get_def: Dictionary = AppContainer.content_db.get_fish(get_sp)

	confirm_give_icon.texture = _load_texture(FISH_DIR + give_sp + ".png")
	confirm_give_name.text = String(give_def.get("name", give_sp))
	confirm_give_meta.text = "%s · %s" % [String(give_def.get("rarity", "common")).to_upper(), give_sz.capitalize()]
	confirm_give_meta.add_theme_color_override("font_color", RARITY_COLORS.get(String(give_def.get("rarity", "common")), Color.WHITE))

	confirm_get_icon.texture = _load_texture(FISH_DIR + get_sp + ".png")
	confirm_get_name.text = String(get_def.get("name", get_sp))
	confirm_get_meta.text = "%s · %s" % [String(get_def.get("rarity", "common")).to_upper(), get_sz.capitalize()]
	confirm_get_meta.add_theme_color_override("font_color", RARITY_COLORS.get(String(get_def.get("rarity", "common")), Color.WHITE))

	trade_confirm_modal.visible = true


func _on_confirm_accept_trade() -> void:
	trade_confirm_modal.visible = false
	if _pending_trade_confirm.is_empty():
		return
	var trade_id: String = String(_pending_trade_confirm.get("trade_id", ""))
	_pending_trade_confirm = {}
	var res: Dictionary = AppContainer.accept_trade(trade_id)
	if bool(res.get("ok", false)):
		sfx_requested.emit("catch_success", 1.05)
		var rec_sp: String = String(res.get("received_species_id", ""))
		var rec_def: Dictionary = AppContainer.content_db.get_fish(rec_sp)
		EventBus.toast_requested.emit("Trade complete! Got %s" % String(rec_def.get("name", rec_sp)), "achievement")
	else:
		sfx_requested.emit("escape", 1.0)
		var err: String = String(res.get("error", "error")).replace("_", " ")
		EventBus.toast_requested.emit("Trade failed: %s" % err, "warn")


# ---------------------------------------------------------------------------
# Tab 3: Rankings (FR-COM-005)
# ---------------------------------------------------------------------------
func _refresh_ranks_tab() -> void:
	scope_global_btn.button_pressed = (_rank_scope == "global")
	scope_friends_btn.button_pressed = (_rank_scope == "friends")
	scope_global_btn.modulate = Color(1, 1, 1, 1) if _rank_scope == "global" else Color(0.78, 0.72, 0.66, 1)
	scope_friends_btn.modulate = Color(1, 1, 1, 1) if _rank_scope == "friends" else Color(0.78, 0.72, 0.66, 1)

	for child: Node in ranks_list.get_children():
		child.queue_free()

	var rows: Array[Dictionary] = AppContainer.get_leaderboard(_rank_scope, _rank_metric)
	for r: Dictionary in rows:
		var is_player: bool = bool(r.get("is_player", false))
		var rank_num: int = int(r.get("rank", 1))
		var d_name: String = String(r.get("display_name", "Angler"))
		var val_txt: String = ""
		match _rank_metric:
			"collection_pct":
				val_txt = "%.1f%%" % float(r.get("collection_pct", 0.0))
			"fishing_score":
				val_txt = "%d pts" % int(r.get("fishing_score", 0))
			_:
				val_txt = "Lv %d" % int(r.get("level", 1))

		var card: PanelContainer = PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_card_style(is_player))

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var rk_lbl: Label = Label.new()
		rk_lbl.custom_minimum_size = Vector2(30, 0)
		rk_lbl.text = "#%d" % rank_num
		rk_lbl.add_theme_font_size_override("font_size", 13)
		rk_lbl.add_theme_color_override("font_color", Color(0.68, 0.42, 0.06, 1.0) if rank_num <= 3 else Color(0.28, 0.19, 0.12, 1.0))
		row.add_child(rk_lbl)

		var av: TextureRect = TextureRect.new()
		var av_id: String = String(AppContainer.player_state.equipped_loadout.get("animal_id", "animal_cat")) if is_player else _guess_avatar_for_name(d_name)
		av.texture = _load_texture(AVATAR_DIR + av_id + ".png")
		av.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		av.custom_minimum_size = Vector2(32, 32)
		row.add_child(av)

		var nm_lbl: Label = Label.new()
		nm_lbl.text = ("%s (You)" % d_name) if is_player else d_name
		nm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm_lbl.clip_text = true
		nm_lbl.add_theme_font_size_override("font_size", 12)
		nm_lbl.add_theme_color_override("font_color", Color(0.18, 0.11, 0.06, 1.0))
		row.add_child(nm_lbl)

		var val_lbl: Label = Label.new()
		val_lbl.text = val_txt
		val_lbl.add_theme_font_size_override("font_size", 12)
		val_lbl.add_theme_color_override("font_color", Color(0.20, 0.46, 0.20, 1.0))
		row.add_child(val_lbl)

		ranks_list.add_child(card)


func _guess_avatar_for_name(d_name: String) -> String:
	var low: String = d_name.to_lower()
	if "fox" in low:
		return "animal_fox"
	if "bear" in low:
		return "animal_bear"
	if "frog" in low:
		return "animal_frog"
	if "otter" in low:
		return "animal_otter"
	if "dog" in low:
		return "animal_dog"
	return "animal_cat"


# ---------------------------------------------------------------------------
# Tab 4: Bonus / Rewarded Ads (FR-AGE-005)
# ---------------------------------------------------------------------------
func _refresh_bonus_tab() -> void:
	var can_ads: bool = (AppContainer.ad_service != null and AppContainer.ad_service.can_show_ads(AppContainer.player_state))
	if can_ads:
		age_status_label.text = "Verified 13+ · Optional Rewarded Ads Enabled (Mock)"
	else:
		age_status_label.text = "Ads disabled until 13+ age check is verified."
	ad_coins_btn.disabled = not can_ads
	ad_bait_btn.disabled = not can_ads


func _open_ad_preview(reward_type: String) -> void:
	if not AppContainer.is_ads_enabled():
		return
	sfx_requested.emit("ui_click", 1.0)
	_pending_ad_reward = reward_type
	if reward_type == "coins":
		ad_preview_body.text = "Previewing optional mock ad...\n\nComplete to claim +50 Coins!"
	else:
		ad_preview_body.text = "Previewing optional mock ad...\n\nComplete to claim +3 Garden Worm Bait!"
	ad_preview_modal.visible = true


func _on_claim_ad_reward() -> void:
	ad_preview_modal.visible = false
	if _pending_ad_reward == "":
		return
	var r_type: String = _pending_ad_reward
	_pending_ad_reward = ""
	var res: Dictionary = AppContainer.watch_rewarded_ad(r_type)
	if bool(res.get("ok", false)):
		var amt: int = int(res.get("amount", 0))
		var msg: String = "Rewarded +%d Coins!" % amt if r_type == "coins" else "Rewarded +%d Worm Bait!" % amt
		EventBus.toast_requested.emit(msg, "coin")
	else:
		EventBus.toast_requested.emit("Ad unavailable: %s" % String(res.get("error", "error")), "warn")


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
func _make_section_label(text_val: String) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text_val
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.86, 0.62, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.18, 0.11, 0.06, 1.0))
	lbl.add_theme_constant_override("outline_size", 2)
	return lbl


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


func _load_texture(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
