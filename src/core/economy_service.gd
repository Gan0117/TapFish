class_name EconomyService
extends RefCounted
## Pure economy logic: pricing, daily bonus fish, selling (with Favorite lock),
## purchasing (strictly rejecting achievement-exclusive items), and bait consumption.
## ZERO UI/SceneTree/OS clock dependencies.

var _db: ContentDB


func _init(content_db: ContentDB) -> void:
	_db = content_db


## Deterministic daily bonus species selection from a YYYY-MM-DD real date string (FR-MKT-003).
## When unlocked_biomes is non-empty, only species eligible in at least one unlocked biome are considered.
func get_daily_bonus_species_id(real_date_ymd: String, unlocked_biomes: Array = []) -> String:
	var all_ids: Array[String] = _db.get_all_fish_ids_sorted()
	if all_ids.is_empty():
		return ""
	var ids: Array[String] = []
	if unlocked_biomes.is_empty():
		ids = all_ids
	else:
		for species_id: String in all_ids:
			var sp: Dictionary = _db.get_fish(species_id)
			var biomes_var: Variant = sp.get("biomes", [])
			if not (biomes_var is Array):
				continue
			for b_var: Variant in biomes_var as Array:
				if unlocked_biomes.has(String(b_var)):
					ids.append(species_id)
					break
		if ids.is_empty():
			ids = all_ids
	# Deterministic FNV-1a style 32-bit hash across platforms/runs
	var h: int = 2166136261
	for i: int in range(real_date_ymd.length()):
		h = h ^ real_date_ymd.unicode_at(i)
		h = int((h * 16777619) & 0x7FFFFFFF)
	var idx: int = posmod(h, ids.size())
	return ids[idx]


## Calculates unit sell price = base_price * rarity_mult * size_mult * daily_bonus_mult (FR-MKT-002, FR-MKT-003).
func calculate_fish_price(
	species_id: String,
	size: String,
	daily_bonus_species_id: String = ""
) -> int:
	var species: Dictionary = _db.get_fish(species_id)
	if species.is_empty():
		return 0
	var base_price: float = float(species.get("base_price", 10))
	var rarity: String = String(species.get("rarity", "common"))
	var rarity_mults: Dictionary = _db.get_tuning_dict("rarity_price_multipliers")
	var size_mults: Dictionary = _db.get_tuning_dict("size_price_multipliers")
	var r_mult: float = float(rarity_mults.get(rarity, 1.0))
	var s_mult: float = float(size_mults.get(size, 1.0))
	var bonus_mult: float = 1.0
	if daily_bonus_species_id != "" and species_id == daily_bonus_species_id:
		bonus_mult = float(_db.get_tuning_value("daily_bonus_multiplier", 2.0))
	return maxi(1, int(round(base_price * r_mult * s_mult * bonus_mult)))


## Sells up to `count` of a species+size. Respects Favorite lock unless allow_favorite is true (FR-MKT-005).
## tradeable_filter: -1 = any stack (default), 0 = non-tradeable only, 1 = tradeable only.
## Returns total coins earned.
func sell_fish(
	player_state: PlayerState,
	species_id: String,
	size: String,
	count: int,
	allow_favorite: bool = false,
	daily_bonus_species_id: String = "",
	tradeable_filter: int = -1
) -> int:
	if count <= 0:
		return 0
	var unit_price: int = calculate_fish_price(species_id, size, daily_bonus_species_id)
	if unit_price <= 0:
		return 0
	var removed: int = player_state.remove_fish(species_id, size, count, allow_favorite, tradeable_filter)
	if removed <= 0:
		return 0
	var earned: int = unit_price * removed
	player_state.coins += earned
	return earned


## Sells all non-favorite fish in the player's inventory (FR-MKT-004, FR-MKT-005).
## Returns { coins_earned: int, fish_sold: int }.
func sell_all_unfavorited(
	player_state: PlayerState,
	daily_bonus_species_id: String = ""
) -> Dictionary:
	var coins_earned: int = 0
	var fish_sold: int = 0
	var remaining_inventory: Array[Dictionary] = []

	for row: Dictionary in player_state.inventory:
		if bool(row.get("is_favorite", false)):
			remaining_inventory.append(row)
			continue
		var qty: int = int(row.get("count", 0))
		if qty <= 0:
			continue
		var species_id: String = String(row.get("species_id", ""))
		var size: String = String(row.get("size", "small"))
		var unit_price: int = calculate_fish_price(species_id, size, daily_bonus_species_id)
		coins_earned += unit_price * qty
		fish_sold += qty

	player_state.inventory = remaining_inventory
	player_state.coins += coins_earned
	return {
		"coins_earned": coins_earned,
		"fish_sold": fish_sold,
	}


## Purchases a market item (pole, bait, bobber, avatar, cosmetic, biome).
## Strictly rejects achievement-exclusive items (FR-ACH-003).
## Returns { ok: bool, error: String, cost: int }.
func buy_item(
	player_state: PlayerState,
	item_type: String,
	item_id: String,
	quantity: int = 1
) -> Dictionary:
	if quantity <= 0:
		return { "ok": false, "error": "invalid_quantity", "cost": 0 }

	var item: Dictionary = _db.get_item(item_type, item_id)
	if item.is_empty():
		return { "ok": false, "error": "item_not_found", "cost": 0 }

	# FR-ACH-003: Achievement-exclusive items can never be purchased in the market.
	if bool(item.get("is_achievement_exclusive", false)):
		return { "ok": false, "error": "achievement_exclusive", "cost": 0 }

	var unlock_level: int = int(item.get("unlock_level", 1))
	if player_state.level < unlock_level:
		return { "ok": false, "error": "level_too_low", "cost": 0 }

	var is_consumable: bool = (item_type == "bait")
	if not is_consumable and player_state.has_item(item_type, item_id):
		return { "ok": false, "error": "already_owned", "cost": 0 }

	var unit_cost: int = int(item.get("unlock_coins", item.get("price", 0)))
	var total_cost: int = unit_cost * (quantity if is_consumable else 1)
	if total_cost < 0:
		return { "ok": false, "error": "invalid_price", "cost": 0 }

	if player_state.coins < total_cost:
		return { "ok": false, "error": "insufficient_coins", "cost": total_cost }

	player_state.coins -= total_cost
	player_state.grant_item(item_type, item_id, quantity if is_consumable else 1, "market")
	return { "ok": true, "error": "", "cost": total_cost }


## Handles bait consumption rule per FR-BAIT-003 (v0.6 leisure tap-to-catch):
## - "caught": bait IS consumed
## - "missed_bite": bait is KEPT
## - "escaped": retained only for backwards-compatible unit callers (consumes bait)
## Returns true if 1 bait was consumed, false otherwise.
func handle_bait_after_attempt(player_state: PlayerState, outcome: String) -> bool:
	if outcome != "caught" and outcome != "escaped":
		return false
	var equipped_bait_id: String = String(player_state.equipped_loadout.get("bait_id", ""))
	if equipped_bait_id == "":
		return false
	var consumed: bool = player_state.consume_item("bait", equipped_bait_id, 1)
	if consumed and player_state.get_item_quantity("bait", equipped_bait_id) <= 0:
		player_state.equipped_loadout["bait_id"] = ""
	return consumed
