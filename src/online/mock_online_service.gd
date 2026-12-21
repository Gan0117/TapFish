class_name MockOnlineService
extends OnlineService
## Deterministic local mock implementation of Phase 2 Community features:
## friends, relationship levels, daily gifts, tradeable-only fish trading (daily cap 5),
## and global/friends leaderboards (FR-COM-001..006, NFR-ONL-002).

const DAILY_TRADE_CAP: int = 5
const RELATIONSHIP_XP_PER_LEVEL: int = 100
const GIFT_RELATIONSHIP_XP: int = 25
const TRADE_RELATIONSHIP_XP: int = 40

var _friends: Array[Dictionary] = []
var _addable_directory: Dictionary = {}
var _gifts: Array[Dictionary] = []
var _trades: Array[Dictionary] = []
var _global_rivals: Array[Dictionary] = []
var _sent_gifts_by_date: Dictionary = {} # "friend_id|YYYY-MM-DD" -> true
var _trades_used_by_date: Dictionary = {} # "YYYY-MM-DD" -> int
var _id_counter: int = 100


func _init() -> void:
	_seed_mock_data()


func is_mock() -> bool:
	return true


func _seed_mock_data() -> void:
	_friends = [
		{
			"friend_id": "mock_mochi_cat",
			"display_name": "MochiCat",
			"friend_code": "MOCHI-1001",
			"animal_id": "animal_cat",
			"level": 6,
			"unique_species": 11,
			"fishing_score": 1420,
			"relationship_xp": 130,
			"relationship_level": 2,
		},
		{
			"friend_id": "mock_river_fox",
			"display_name": "RiverFox",
			"friend_code": "RIVER-2042",
			"animal_id": "animal_fox",
			"level": 8,
			"unique_species": 14,
			"fishing_score": 2180,
			"relationship_xp": 60,
			"relationship_level": 1,
		},
		{
			"friend_id": "mock_captain_bear",
			"display_name": "CaptainBear",
			"friend_code": "BEAR-3399",
			"animal_id": "animal_bear",
			"level": 11,
			"unique_species": 18,
			"fishing_score": 3350,
			"relationship_xp": 215,
			"relationship_level": 3,
		},
		{
			"friend_id": "mock_pond_frog",
			"display_name": "PondFrog",
			"friend_code": "FROG-4050",
			"animal_id": "animal_frog",
			"level": 4,
			"unique_species": 8,
			"fishing_score": 890,
			"relationship_xp": 20,
			"relationship_level": 1,
		},
	]

	_addable_directory = {
		"SUNNY-7777": {
			"friend_id": "mock_sunny_otter",
			"display_name": "SunnyOtter",
			"friend_code": "SUNNY-7777",
			"animal_id": "animal_otter",
			"level": 5,
			"unique_species": 10,
			"fishing_score": 1210,
			"relationship_xp": 0,
			"relationship_level": 1,
		},
	}

	_gifts = [
		{
			"gift_id": "gift_seed_01",
			"direction": "incoming",
			"friend_id": "mock_mochi_cat",
			"friend_name": "MochiCat",
			"gift_type": "coins",
			"gift_item_id": "",
			"amount": 25,
			"claimed": false,
			"sent_date": "2026-12-20",
		},
		{
			"gift_id": "gift_seed_02",
			"direction": "incoming",
			"friend_id": "mock_river_fox",
			"friend_name": "RiverFox",
			"gift_type": "bait",
			"gift_item_id": "bait_worm",
			"amount": 3,
			"claimed": false,
			"sent_date": "2026-12-20",
		},
	]

	# Sample incoming trade: friend offers a tradeable Lantern Koi (medium) for a tradeable Pond Carp (small)
	_trades = [
		{
			"trade_id": "trade_seed_01",
			"direction": "incoming",
			"friend_id": "mock_mochi_cat",
			"friend_name": "MochiCat",
			"offer_species_id": "fish_koi",
			"offer_size": "medium",
			"request_species_id": "fish_carp",
			"request_size": "small",
			"status": "pending",
			"trade_date": "2026-12-20",
		},
	]

	_global_rivals = [
		{
			"player_id": "rival_sakura_fin",
			"display_name": "SakuraFin",
			"level": 15,
			"unique_species": 21,
			"fishing_score": 4890,
		},
		{
			"player_id": "rival_tide_master",
			"display_name": "TideMaster",
			"level": 12,
			"unique_species": 19,
			"fishing_score": 3720,
		},
		{
			"player_id": "rival_willow_cast",
			"display_name": "WillowCast",
			"level": 7,
			"unique_species": 12,
			"fishing_score": 1680,
		},
	]


func link_account(player_state: PlayerState, display_name: String) -> Dictionary:
	if player_state.under_13_blocked:
		return { "ok": false, "error": "age_restricted" }
	var clean_name: String = display_name.strip_edges()
	if clean_name == "":
		clean_name = player_state.display_name if player_state.display_name != "" else "Angler"
	player_state.display_name = clean_name
	player_state.account_linked = true
	if player_state.account_id == "":
		player_state.account_id = "mock_acct_%s" % _generate_code(clean_name).replace("-", "_")
	if player_state.friend_code == "":
		player_state.friend_code = "TAP-%s" % _generate_code(clean_name).substr(0, 4)
	return {
		"ok": true,
		"account_id": player_state.account_id,
		"friend_code": player_state.friend_code,
		"display_name": player_state.display_name,
	}


func get_friends() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for f: Dictionary in _friends:
		copy.append(f.duplicate(true))
	return copy


func add_friend_by_code(code: String) -> Dictionary:
	var normalized: String = code.strip_edges().to_upper()
	if normalized == "":
		return { "ok": false, "error": "invalid_code" }
	for f: Dictionary in _friends:
		if String(f.get("friend_code", "")).to_upper() == normalized:
			return { "ok": false, "error": "already_friends" }
	if _addable_directory.has(normalized):
		var entry: Dictionary = (_addable_directory[normalized] as Dictionary).duplicate(true)
		_friends.append(entry)
		return { "ok": true, "friend": entry.duplicate(true) }
	return { "ok": false, "error": "friend_not_found" }


func get_gifts() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for g: Dictionary in _gifts:
		copy.append(g.duplicate(true))
	return copy


func send_gift(
	friend_id: String,
	gift_type: String,
	item_id: String,
	amount: int,
	real_date_ymd: String
) -> Dictionary:
	var friend: Dictionary = _find_friend(friend_id)
	if friend.is_empty():
		return { "ok": false, "error": "not_friends" }
	if amount <= 0 or (gift_type != "coins" and gift_type != "bait"):
		return { "ok": false, "error": "invalid_gift" }
	var daily_key: String = "%s|%s" % [friend_id, real_date_ymd]
	if _sent_gifts_by_date.has(daily_key):
		return { "ok": false, "error": "daily_gift_limit_reached" }

	_sent_gifts_by_date[daily_key] = true
	_id_counter += 1
	var gift_id: String = "gift_sent_%d" % _id_counter
	var record: Dictionary = {
		"gift_id": gift_id,
		"direction": "outgoing",
		"friend_id": friend_id,
		"friend_name": String(friend.get("display_name", friend_id)),
		"gift_type": gift_type,
		"gift_item_id": item_id,
		"amount": amount,
		"claimed": true,
		"sent_date": real_date_ymd,
	}
	_gifts.append(record)
	var rel: Dictionary = _bump_relationship(friend, GIFT_RELATIONSHIP_XP)
	return {
		"ok": true,
		"gift_id": gift_id,
		"relationship_xp": int(rel["xp"]),
		"relationship_level": int(rel["level"]),
	}


func claim_gift(gift_id: String, player_state: PlayerState) -> Dictionary:
	for g: Dictionary in _gifts:
		if String(g.get("gift_id", "")) != gift_id:
			continue
		if String(g.get("direction", "")) != "incoming":
			return { "ok": false, "error": "not_claimable" }
		if bool(g.get("claimed", false)):
			return { "ok": false, "error": "already_claimed" }

		g["claimed"] = true
		var gtype: String = String(g.get("gift_type", "coins"))
		var gitem: String = String(g.get("gift_item_id", ""))
		var amount: int = maxi(0, int(g.get("amount", 0)))
		if gtype == "coins":
			player_state.coins += amount
		elif gtype == "bait" and gitem != "":
			player_state.grant_item("bait", gitem, amount, "gift")

		var friend: Dictionary = _find_friend(String(g.get("friend_id", "")))
		if not friend.is_empty():
			_bump_relationship(friend, 10)

		return {
			"ok": true,
			"gift_type": gtype,
			"gift_item_id": gitem,
			"amount": amount,
		}
	return { "ok": false, "error": "gift_not_found" }


func get_trades() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for t: Dictionary in _trades:
		copy.append(t.duplicate(true))
	return copy


func propose_trade(
	player_state: PlayerState,
	friend_id: String,
	offer_species: String,
	offer_size: String,
	request_species: String,
	request_size: String,
	real_date_ymd: String
) -> Dictionary:
	if not player_state.account_linked:
		return { "ok": false, "error": "account_required" }
	var friend: Dictionary = _find_friend(friend_id)
	if friend.is_empty():
		return { "ok": false, "error": "not_friends" }
	if get_daily_trades_used(real_date_ymd) >= DAILY_TRADE_CAP:
		return { "ok": false, "error": "daily_trade_cap_reached" }
	# NFR-ONL-002: Strictly reject offline / non-tradeable fish
	if player_state.get_fish_count(offer_species, offer_size, 1) < 1:
		return { "ok": false, "error": "not_tradeable" }

	_id_counter += 1
	var trade_id: String = "trade_out_%d" % _id_counter
	var trade: Dictionary = {
		"trade_id": trade_id,
		"direction": "outgoing",
		"friend_id": friend_id,
		"friend_name": String(friend.get("display_name", friend_id)),
		"offer_species_id": offer_species,
		"offer_size": offer_size,
		"request_species_id": request_species,
		"request_size": request_size,
		"status": "pending",
		"trade_date": real_date_ymd,
	}
	_trades.append(trade)
	_increment_daily_trades(real_date_ymd)
	return { "ok": true, "trade_id": trade_id, "trade": trade.duplicate(true) }


func accept_trade(
	player_state: PlayerState,
	trade_id: String,
	real_date_ymd: String
) -> Dictionary:
	if not player_state.account_linked:
		return { "ok": false, "error": "account_required" }
	for t: Dictionary in _trades:
		if String(t.get("trade_id", "")) != trade_id:
			continue
		if String(t.get("status", "")) != "pending":
			return { "ok": false, "error": "trade_not_pending" }

		var direction: String = String(t.get("direction", "incoming"))
		var give_species: String = String(t.get("request_species_id", "")) if direction == "incoming" else String(t.get("offer_species_id", ""))
		var give_size: String = String(t.get("request_size", "small")) if direction == "incoming" else String(t.get("offer_size", "small"))
		var get_species: String = String(t.get("offer_species_id", "")) if direction == "incoming" else String(t.get("request_species_id", ""))
		var get_size: String = String(t.get("offer_size", "small")) if direction == "incoming" else String(t.get("request_size", "small"))

		if direction == "incoming" and get_daily_trades_used(real_date_ymd) >= DAILY_TRADE_CAP:
			return { "ok": false, "error": "daily_trade_cap_reached" }

		# Atomic tradeable-only validation (NFR-ONL-002)
		if player_state.get_fish_count(give_species, give_size, 1) < 1:
			return { "ok": false, "error": "not_tradeable" }

		var removed: int = player_state.remove_fish(give_species, give_size, 1, false, 1)
		if removed < 1:
			return { "ok": false, "error": "tradeable_favorite_locked" }

		# Received fish from an online trade is always tradeable
		player_state.add_fish(get_species, get_size, 1, true)
		var dex_info: Dictionary = player_state.record_fishdex(get_species, get_size, "common", "Trade %s" % real_date_ymd)
		t["status"] = "completed"
		t["completed_date"] = real_date_ymd
		if direction == "incoming":
			_increment_daily_trades(real_date_ymd)

		var friend: Dictionary = _find_friend(String(t.get("friend_id", "")))
		var rel: Dictionary = { "xp": 0, "level": 1 }
		if not friend.is_empty():
			rel = _bump_relationship(friend, TRADE_RELATIONSHIP_XP)

		return {
			"ok": true,
			"trade_id": trade_id,
			"received_species_id": get_species,
			"received_size": get_size,
			"is_new_species": bool(dex_info.get("is_new_species", false)),
			"relationship_level": int(rel["level"]),
		}
	return { "ok": false, "error": "trade_not_found" }


func cancel_trade(trade_id: String) -> Dictionary:
	for t: Dictionary in _trades:
		if String(t.get("trade_id", "")) != trade_id:
			continue
		if String(t.get("status", "")) != "pending":
			return { "ok": false, "error": "trade_not_pending" }
		t["status"] = "cancelled"
		return { "ok": true, "trade_id": trade_id }
	return { "ok": false, "error": "trade_not_found" }


func get_daily_trades_used(real_date_ymd: String) -> int:
	return int(_trades_used_by_date.get(real_date_ymd, 0))


func get_daily_trade_cap() -> int:
	return DAILY_TRADE_CAP


func get_leaderboard(
	scope: String,
	metric: String,
	player_state: PlayerState,
	content_db: ContentDB
) -> Array[Dictionary]:
	var total_species: float = maxf(1.0, float(content_db.get_all_fish().size()))
	var rows: Array[Dictionary] = []

	var player_pct: float = snappedf((float(player_state.get_unique_species_count()) / total_species) * 100.0, 0.1)
	rows.append({
		"player_id": player_state.account_id if player_state.account_id != "" else player_state.player_id,
		"display_name": player_state.display_name,
		"level": player_state.level,
		"collection_pct": player_pct,
		"fishing_score": player_state.get_fishing_score(),
		"is_player": true,
	})

	for f: Dictionary in _friends:
		var f_pct: float = snappedf((float(int(f.get("unique_species", 0))) / total_species) * 100.0, 0.1)
		rows.append({
			"player_id": String(f.get("friend_id", "")),
			"display_name": String(f.get("display_name", "")),
			"level": int(f.get("level", 1)),
			"collection_pct": f_pct,
			"fishing_score": int(f.get("fishing_score", 0)),
			"is_player": false,
		})

	if scope != "friends":
		for r: Dictionary in _global_rivals:
			var r_pct: float = snappedf((float(int(r.get("unique_species", 0))) / total_species) * 100.0, 0.1)
			rows.append({
				"player_id": String(r.get("player_id", "")),
				"display_name": String(r.get("display_name", "")),
				"level": int(r.get("level", 1)),
				"collection_pct": r_pct,
				"fishing_score": int(r.get("fishing_score", 0)),
				"is_player": false,
			})

	var sort_key: String = metric if metric in ["level", "collection_pct", "fishing_score"] else "level"
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var va: float = float(a.get(sort_key, 0.0))
		var vb: float = float(b.get(sort_key, 0.0))
		if absf(va - vb) > 0.0001:
			return va > vb
		return String(a.get("display_name", "")) < String(b.get("display_name", ""))
	)

	for i: int in range(rows.size()):
		rows[i]["rank"] = i + 1

	return rows


func _find_friend(friend_id: String) -> Dictionary:
	for f: Dictionary in _friends:
		if String(f.get("friend_id", "")) == friend_id:
			return f
	return {}


func _bump_relationship(friend: Dictionary, xp_gain: int) -> Dictionary:
	var new_xp: int = int(friend.get("relationship_xp", 0)) + maxi(0, xp_gain)
	var new_level: int = 1 + int(floor(float(new_xp) / float(RELATIONSHIP_XP_PER_LEVEL)))
	friend["relationship_xp"] = new_xp
	friend["relationship_level"] = new_level
	return { "xp": new_xp, "level": new_level }


func _increment_daily_trades(real_date_ymd: String) -> void:
	_trades_used_by_date[real_date_ymd] = get_daily_trades_used(real_date_ymd) + 1


func _generate_code(seed_text: String) -> String:
	var alphabet: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var h: int = 2166136261
	for i: int in range(seed_text.length()):
		h = h ^ seed_text.unicode_at(i)
		h = int((h * 16777619) & 0x7FFFFFFF)
	var out: String = ""
	for _j: int in range(6):
		out += alphabet[posmod(h, alphabet.length())]
		h = int((h / 31) + 137)
	return out
