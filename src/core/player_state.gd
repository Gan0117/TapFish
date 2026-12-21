class_name PlayerState
extends RefCounted
## Pure state model holding player profile, settings, inventory, Fishdex,
## owned items, equipped loadout, unlocked biomes, and achievement progress.
## Uses stable snake_case string IDs only (NFR-ARCH-002).

const SIZE_ORDER: Dictionary = {
	"small": 1,
	"medium": 2,
	"large": 3,
}

# Profile
var player_id: String = "local_player"
var display_name: String = "Angler"
var coins: int = 0
var xp: int = 0
var level: int = 1
var total_catches: int = 0
var rare_catches: int = 0
var legendary_catches: int = 0
var age_verified: bool = false
var birth_year: int = 0
var under_13_blocked: bool = false

# Phase 2 Online Account
var account_linked: bool = false
var account_id: String = ""
var friend_code: String = ""

# Settings
var settings: Dictionary = {
	"music_vol": 0.7,
	"sfx_vol": 0.85,
	"haptics_enabled": true,
	"language": "en",
}

# Phase 1b Onboarding flags
var tutorial_completed: bool = false
var starter_selected: bool = false

# Inventory rows: Array of Dictionaries:
# { species_id: String, size: String, count: int, is_favorite: bool, is_tradeable: bool }
var inventory: Array[Dictionary] = []

# Fishdex entries keyed by species_id:
# { species_id: String, first_caught_at: String, total_caught: int, best_size: String, sizes_caught: Array[String] }
var fishdex_entries: Dictionary = {}

# Owned items keyed by "item_type:item_id":
# { item_type: String, item_id: String, quantity: int, acquired_from: String }
var owned_items: Dictionary = {}

# Equipped loadout
var equipped_loadout: Dictionary = {
	"biome_id": "biome_pond",
	"pole_id": "pole_wooden",
	"bait_id": "",
	"bobber_id": "bobber_cork",
	"animal_id": "animal_cat",
	"hat_id": "",
	"outfit_id": "",
	"accessory_id": "",
}

# Achievement progress keyed by achievement_id:
# { achievement_id: String, unlocked: bool, unlocked_at: String, progress: int }
var achievement_progress: Dictionary = {}

# Unlocked biome IDs
var unlocked_biomes: Array[String] = ["biome_pond"]


func _init() -> void:
	reset_to_defaults()


## Resets the player state to a fresh new-game configuration.
func reset_to_defaults() -> void:
	player_id = "local_player"
	display_name = "Angler"
	coins = 0
	xp = 0
	level = 1
	total_catches = 0
	rare_catches = 0
	legendary_catches = 0
	age_verified = false
	birth_year = 0
	under_13_blocked = false
	account_linked = false
	account_id = ""
	friend_code = ""

	settings = {
		"music_vol": 0.7,
		"sfx_vol": 0.85,
		"haptics_enabled": true,
		"language": "en",
	}
	tutorial_completed = false
	starter_selected = false

	inventory.clear()
	fishdex_entries.clear()
	owned_items.clear()
	achievement_progress.clear()
	unlocked_biomes = ["biome_pond"]

	equipped_loadout = {
		"biome_id": "biome_pond",
		"pole_id": "pole_wooden",
		"bait_id": "",
		"bobber_id": "bobber_cork",
		"animal_id": "animal_cat",
		"hat_id": "",
		"outfit_id": "",
		"accessory_id": "",
	}

	# Grant starter gear
	grant_item("pole", "pole_wooden", 1, "starter")
	grant_item("bobber", "bobber_cork", 1, "starter")
	grant_item("avatar", "animal_cat", 1, "starter")
	grant_item("avatar", "animal_dog", 1, "starter")
	grant_item("avatar", "animal_bear", 1, "starter")
	grant_item("avatar", "animal_frog", 1, "starter")
	grant_item("avatar", "animal_fox", 1, "starter")


## Strict 13+ neutral age gate validation (FR-AGE-001, FR-AGE-002).
## Persists lock once under_13_blocked is true (cannot be bypassed by retrying).
## Does NOT retain birth_year for under-13 users (AGENTS.md §5.4).
## Returns true if the player is 13 or older and allowed to enter.
func check_age_gate(
	input_birth_year: int,
	current_year: int,
	input_birth_month: int = 0,
	current_month: int = 0
) -> bool:
	if under_13_blocked:
		return false
	if input_birth_year <= 1900 or input_birth_year > current_year:
		return false
	var age: int = current_year - input_birth_year
	if input_birth_month >= 1 and input_birth_month <= 12 and current_month >= 1 and current_month <= 12:
		if current_month < input_birth_month:
			age -= 1
	if age < 13:
		age_verified = false
		under_13_blocked = true
		birth_year = 0
		return false
	birth_year = input_birth_year
	age_verified = true
	under_13_blocked = false
	account_linked = false
	account_id = ""
	friend_code = ""
	return true


## Adds caught fish to inventory. Offline Phase 1 catches default to is_tradeable = false (NFR-ONL-002).
func add_fish(
	species_id: String,
	size: String,
	count: int = 1,
	is_tradeable: bool = false
) -> void:
	if count <= 0 or species_id == "" or size == "":
		return
	for row: Dictionary in inventory:
		if (
			String(row.get("species_id", "")) == species_id
			and String(row.get("size", "")) == size
			and bool(row.get("is_tradeable", false)) == is_tradeable
		):
			row["count"] = int(row.get("count", 0)) + count
			return
	inventory.append({
		"species_id": species_id,
		"size": size,
		"count": count,
		"is_favorite": false,
		"is_tradeable": is_tradeable,
	})


## Removes fish from inventory. Respects is_favorite unless allow_favorite is true.
## only_tradeable_filter: -1 = any stack (default), 0 = offline/non-tradeable only, 1 = tradeable only.
## Returns the actual number of fish removed.
func remove_fish(
	species_id: String,
	size: String,
	count: int = 1,
	allow_favorite: bool = false,
	only_tradeable_filter: int = -1
) -> int:
	if count <= 0:
		return 0
	var remaining: int = count
	var removed: int = 0
	var i: int = inventory.size() - 1
	while i >= 0 and remaining > 0:
		var row: Dictionary = inventory[i]
		if String(row.get("species_id", "")) != species_id or String(row.get("size", "")) != size:
			i -= 1
			continue
		if only_tradeable_filter == 0 and bool(row.get("is_tradeable", false)):
			i -= 1
			continue
		if only_tradeable_filter == 1 and not bool(row.get("is_tradeable", false)):
			i -= 1
			continue
		if bool(row.get("is_favorite", false)) and not allow_favorite:
			i -= 1
			continue
		var available: int = int(row.get("count", 0))
		var take: int = mini(available, remaining)
		available -= take
		remaining -= take
		removed += take
		if available <= 0:
			inventory.remove_at(i)
		else:
			row["count"] = available
		i -= 1
	return removed


## Toggles is_favorite on a matching inventory row keyed by (species_id, size, is_tradeable).
## Returns the new favorite value.
func toggle_favorite(species_id: String, size: String, is_tradeable: bool = false) -> bool:
	for row: Dictionary in inventory:
		if (
			String(row.get("species_id", "")) == species_id
			and String(row.get("size", "")) == size
			and bool(row.get("is_tradeable", false)) == is_tradeable
		):
			var next_state: bool = not bool(row.get("is_favorite", false))
			row["is_favorite"] = next_state
			return next_state
	return false


## Returns total count of a species+size currently owned.
## only_tradeable_filter: -1 = any stack (default), 0 = non-tradeable only, 1 = tradeable only.
func get_fish_count(species_id: String, size: String = "", only_tradeable_filter: int = -1) -> int:
	var total: int = 0
	for row: Dictionary in inventory:
		if String(row.get("species_id", "")) != species_id:
			continue
		if size != "" and String(row.get("size", "")) != size:
			continue
		if only_tradeable_filter == 0 and bool(row.get("is_tradeable", false)):
			continue
		if only_tradeable_filter == 1 and not bool(row.get("is_tradeable", false)):
			continue
		total += int(row.get("count", 0))
	return total


## Returns weighted fishing score for Phase 2 leaderboards.
func get_fishing_score() -> int:
	return (total_catches * 10) + (rare_catches * 50) + (legendary_catches * 200) + (get_unique_species_count() * 75)


func is_fish_favorite(species_id: String, size: String, is_tradeable: bool = false) -> bool:
	for row: Dictionary in inventory:
		if (
			String(row.get("species_id", "")) == species_id
			and String(row.get("size", "")) == size
			and bool(row.get("is_tradeable", false)) == is_tradeable
		):
			if bool(row.get("is_favorite", false)):
				return true
	return false


## Records a species catch in the Fishdex and updates lifetime counters.
## Returns { is_new_species: bool, is_new_record: bool }.
func record_fishdex(
	species_id: String,
	size: String,
	rarity: String = "common",
	timestamp_label: String = ""
) -> Dictionary:
	total_catches += 1
	if rarity == "rare":
		rare_catches += 1
	elif rarity == "legendary":
		legendary_catches += 1

	var is_new_species: bool = not fishdex_entries.has(species_id)
	var is_new_record: bool = false

	if is_new_species:
		is_new_record = true
		var sizes: Array[String] = [size]
		fishdex_entries[species_id] = {
			"species_id": species_id,
			"first_caught_at": timestamp_label,
			"total_caught": 1,
			"best_size": size,
			"sizes_caught": sizes,
		}
	else:
		var entry: Dictionary = fishdex_entries[species_id]
		entry["total_caught"] = int(entry.get("total_caught", 0)) + 1
		var current_best: String = String(entry.get("best_size", "small"))
		if int(SIZE_ORDER.get(size, 0)) > int(SIZE_ORDER.get(current_best, 0)):
			entry["best_size"] = size
			is_new_record = true
		var sizes_variant: Variant = entry.get("sizes_caught", [])
		var sizes_arr: Array[String] = []
		if sizes_variant is Array:
			for s: Variant in sizes_variant as Array:
				var s_str: String = String(s)
				if not sizes_arr.has(s_str):
					sizes_arr.append(s_str)
		if not sizes_arr.has(size):
			sizes_arr.append(size)
		entry["sizes_caught"] = sizes_arr

	return {
		"is_new_species": is_new_species,
		"is_new_record": is_new_record,
	}


## Computes the XP required to advance from current_level to current_level + 1.
static func xp_required_for_level(
	current_level: int,
	xp_base: float = 50.0,
	xp_exponent: float = 1.45
) -> int:
	return maxi(1, int(round(xp_base * pow(float(maxi(1, current_level)), xp_exponent))))


## Awards XP and processes level-ups up to max_level.
## Returns { levels_gained: int, new_level: int, leveled_up: bool }.
func add_xp(
	amount: int,
	max_level: int = 50,
	xp_base: float = 50.0,
	xp_exponent: float = 1.45
) -> Dictionary:
	var levels_gained: int = 0
	if amount > 0:
		xp += amount
		while level < max_level:
			var needed: int = xp_required_for_level(level, xp_base, xp_exponent)
			if xp >= needed:
				xp -= needed
				level += 1
				levels_gained += 1
			else:
				break
		if level >= max_level:
			xp = 0
	return {
		"levels_gained": levels_gained,
		"new_level": level,
		"leveled_up": levels_gained > 0,
	}


func get_item_key(item_type: String, item_id: String) -> String:
	return "%s:%s" % [item_type, item_id]


func grant_item(
	item_type: String,
	item_id: String,
	quantity: int = 1,
	acquired_from: String = "market"
) -> void:
	if item_type == "biome":
		if not unlocked_biomes.has(item_id):
			unlocked_biomes.append(item_id)
		return
	var key: String = get_item_key(item_type, item_id)
	if owned_items.has(key):
		var row: Dictionary = owned_items[key]
		if item_type == "bait":
			row["quantity"] = int(row.get("quantity", 0)) + maxi(0, quantity)
		else:
			row["quantity"] = maxi(1, int(row.get("quantity", 1)))
	else:
		owned_items[key] = {
			"item_type": item_type,
			"item_id": item_id,
			"quantity": maxi(0, quantity),
			"acquired_from": acquired_from,
		}


func has_item(item_type: String, item_id: String) -> bool:
	if item_type == "biome":
		return unlocked_biomes.has(item_id)
	var key: String = get_item_key(item_type, item_id)
	if not owned_items.has(key):
		return false
	return int((owned_items[key] as Dictionary).get("quantity", 0)) > 0


func get_item_quantity(item_type: String, item_id: String) -> int:
	var key: String = get_item_key(item_type, item_id)
	if not owned_items.has(key):
		return 0
	return int((owned_items[key] as Dictionary).get("quantity", 0))


func consume_item(item_type: String, item_id: String, quantity: int = 1) -> bool:
	if quantity <= 0:
		return false
	var key: String = get_item_key(item_type, item_id)
	if not owned_items.has(key):
		return false
	var row: Dictionary = owned_items[key]
	var current_qty: int = int(row.get("quantity", 0))
	if current_qty < quantity:
		return false
	row["quantity"] = current_qty - quantity
	return true


func equip_slot(slot_key: String, item_id: String) -> bool:
	if not equipped_loadout.has(slot_key):
		return false
	equipped_loadout[slot_key] = item_id
	return true


func get_unique_species_count() -> int:
	return fishdex_entries.size()


func get_species_with_all_sizes_count() -> int:
	var count: int = 0
	for species_id: String in fishdex_entries.keys():
		var entry: Dictionary = fishdex_entries[species_id]
		var sizes_variant: Variant = entry.get("sizes_caught", [])
		if sizes_variant is Array:
			var arr: Array = sizes_variant as Array
			if arr.has("small") and arr.has("medium") and arr.has("large"):
				count += 1
	return count


func is_achievement_unlocked(achievement_id: String) -> bool:
	if not achievement_progress.has(achievement_id):
		return false
	return bool((achievement_progress[achievement_id] as Dictionary).get("unlocked", false))


func to_dict() -> Dictionary:
	return {
		"player_profile": {
			"player_id": player_id,
			"display_name": display_name,
			"coins": coins,
			"xp": xp,
			"level": level,
			"total_catches": total_catches,
			"rare_catches": rare_catches,
			"legendary_catches": legendary_catches,
			"age_verified": age_verified,
			"birth_year": birth_year,
			"under_13_blocked": under_13_blocked,
			"account_linked": account_linked,
			"account_id": account_id,
			"friend_code": friend_code,
			"unlocked_biomes": unlocked_biomes.duplicate(),
		},
		"player_settings": {
			"music_vol": float(settings.get("music_vol", 0.7)),
			"sfx_vol": float(settings.get("sfx_vol", 0.85)),
			"haptics_enabled": bool(settings.get("haptics_enabled", true)),
			"language": String(settings.get("language", "en")),
			"tutorial_completed": tutorial_completed,
			"starter_selected": starter_selected,
		},
		"inventory": inventory.duplicate(true),
		"fishdex_entries": fishdex_entries.duplicate(true),
		"owned_items": owned_items.duplicate(true),
		"equipped_loadout": equipped_loadout.duplicate(true),
		"achievement_progress": achievement_progress.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	reset_to_defaults()

	var profile: Dictionary = data.get("player_profile", {})
	if not profile.is_empty():
		player_id = String(profile.get("player_id", player_id))
		display_name = String(profile.get("display_name", display_name))
		coins = maxi(0, int(profile.get("coins", 0)))
		xp = maxi(0, int(profile.get("xp", 0)))
		level = maxi(1, int(profile.get("level", 1)))
		total_catches = maxi(0, int(profile.get("total_catches", 0)))
		rare_catches = maxi(0, int(profile.get("rare_catches", 0)))
		legendary_catches = maxi(0, int(profile.get("legendary_catches", 0)))
		age_verified = bool(profile.get("age_verified", false))
		birth_year = int(profile.get("birth_year", 0))
		under_13_blocked = bool(profile.get("under_13_blocked", false))
		account_linked = bool(profile.get("account_linked", false))
		account_id = String(profile.get("account_id", ""))
		friend_code = String(profile.get("friend_code", ""))
		var biomes_variant: Variant = profile.get("unlocked_biomes", ["biome_pond"])
		if biomes_variant is Array:
			unlocked_biomes.clear()
			for b: Variant in biomes_variant as Array:
				var b_str: String = String(b)
				if b_str != "" and not unlocked_biomes.has(b_str):
					unlocked_biomes.append(b_str)
		if not unlocked_biomes.has("biome_pond"):
			unlocked_biomes.append("biome_pond")

	var loaded_settings: Dictionary = data.get("player_settings", {})
	if not loaded_settings.is_empty():
		for k: Variant in loaded_settings.keys():
			var sk: String = String(k)
			if sk == "tutorial_completed":
				tutorial_completed = bool(loaded_settings[k])
			elif sk == "starter_selected":
				starter_selected = bool(loaded_settings[k])
			else:
				settings[sk] = loaded_settings[k]

	var loaded_inv: Variant = data.get("inventory", [])
	if loaded_inv is Array:
		inventory.clear()
		for row_var: Variant in loaded_inv as Array:
			if row_var is Dictionary:
				var row: Dictionary = row_var as Dictionary
				inventory.append({
					"species_id": String(row.get("species_id", "")),
					"size": String(row.get("size", "small")),
					"count": maxi(0, int(row.get("count", 0))),
					"is_favorite": bool(row.get("is_favorite", false)),
					"is_tradeable": bool(row.get("is_tradeable", false)),
				})

	var loaded_dex: Variant = data.get("fishdex_entries", {})
	if loaded_dex is Dictionary:
		fishdex_entries.clear()
		for k: Variant in (loaded_dex as Dictionary).keys():
			var entry: Variant = (loaded_dex as Dictionary)[k]
			if entry is Dictionary:
				fishdex_entries[String(k)] = (entry as Dictionary).duplicate(true)

	var loaded_items: Variant = data.get("owned_items", {})
	if loaded_items is Dictionary:
		for k: Variant in (loaded_items as Dictionary).keys():
			var item: Variant = (loaded_items as Dictionary)[k]
			if item is Dictionary:
				owned_items[String(k)] = (item as Dictionary).duplicate(true)

	var loaded_loadout: Variant = data.get("equipped_loadout", {})
	if loaded_loadout is Dictionary:
		for k: Variant in (loaded_loadout as Dictionary).keys():
			var sk: String = String(k)
			if equipped_loadout.has(sk):
				equipped_loadout[sk] = String((loaded_loadout as Dictionary)[k])

	var loaded_ach: Variant = data.get("achievement_progress", {})
	if loaded_ach is Dictionary:
		achievement_progress.clear()
		for k: Variant in (loaded_ach as Dictionary).keys():
			var ach: Variant = (loaded_ach as Dictionary)[k]
			if ach is Dictionary:
				achievement_progress[String(k)] = (ach as Dictionary).duplicate(true)
