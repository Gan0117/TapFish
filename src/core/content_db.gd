class_name ContentDB
extends RefCounted
## Data-driven registry for all TapFish definitions (stable snake_case string IDs).
## Pure logic: no SceneTree, UI, or wall-clock dependencies.

const DEFAULT_DATA_DIR: String = "res://data"

var tuning: Dictionary = {}
var biomes: Dictionary = {}
var fish: Dictionary = {}
var poles: Dictionary = {}
var baits: Dictionary = {}
var bobbers: Dictionary = {}
var avatars: Dictionary = {}
var cosmetics: Dictionary = {}
var achievements: Dictionary = {}

var _biome_order: Array[String] = []
var _fish_order: Array[String] = []
var _pole_order: Array[String] = []
var _bait_order: Array[String] = []
var _bobber_order: Array[String] = []
var _avatar_order: Array[String] = []
var _cosmetic_order: Array[String] = []
var _achievement_order: Array[String] = []
var _loaded: bool = false


## Loads all JSON content files from the specified directory.
func load_from_dir(data_dir: String = DEFAULT_DATA_DIR) -> bool:
	var tuning_data: Dictionary = _read_json_dict(data_dir.path_join("tuning.json"))
	var biomes_data: Dictionary = _read_json_dict(data_dir.path_join("biomes.json"))
	var fish_data: Dictionary = _read_json_dict(data_dir.path_join("fish.json"))
	var poles_data: Dictionary = _read_json_dict(data_dir.path_join("poles.json"))
	var bait_data: Dictionary = _read_json_dict(data_dir.path_join("bait.json"))
	var avatars_data: Dictionary = _read_json_dict(data_dir.path_join("avatars.json"))
	var cosmetics_data: Dictionary = _read_json_dict(data_dir.path_join("cosmetics.json"))
	var achievements_data: Dictionary = _read_json_dict(data_dir.path_join("achievements.json"))

	if tuning_data.is_empty() or fish_data.is_empty():
		return false

	load_from_dicts(
		tuning_data,
		biomes_data,
		fish_data,
		poles_data,
		bait_data,
		avatars_data,
		cosmetics_data,
		achievements_data
	)
	return true


## Populates the registry from pre-parsed dictionaries (useful for unit tests).
func load_from_dicts(
	tuning_data: Dictionary,
	biomes_data: Dictionary,
	fish_data: Dictionary,
	poles_data: Dictionary,
	bait_data: Dictionary,
	avatars_data: Dictionary,
	cosmetics_data: Dictionary,
	achievements_data: Dictionary
) -> void:
	tuning = tuning_data.duplicate(true)

	biomes.clear()
	_biome_order.clear()
	_index_array(biomes_data.get("biomes", []), biomes, _biome_order)

	fish.clear()
	_fish_order.clear()
	_index_array(fish_data.get("fish", []), fish, _fish_order)

	poles.clear()
	_pole_order.clear()
	_index_array(poles_data.get("poles", []), poles, _pole_order)

	baits.clear()
	_bait_order.clear()
	_index_array(bait_data.get("baits", []), baits, _bait_order)

	bobbers.clear()
	_bobber_order.clear()
	_index_array(bait_data.get("bobbers", []), bobbers, _bobber_order)

	avatars.clear()
	_avatar_order.clear()
	_index_array(avatars_data.get("avatars", []), avatars, _avatar_order)

	cosmetics.clear()
	_cosmetic_order.clear()
	_index_array(cosmetics_data.get("cosmetics", []), cosmetics, _cosmetic_order)

	achievements.clear()
	_achievement_order.clear()
	_index_array(achievements_data.get("achievements", []), achievements, _achievement_order)

	_loaded = true


func is_loaded() -> bool:
	return _loaded


func get_tuning_value(key: String, default_value: Variant = null) -> Variant:
	return tuning.get(key, default_value)


func get_tuning_dict(key: String) -> Dictionary:
	var val: Variant = tuning.get(key, {})
	if val is Dictionary:
		return val as Dictionary
	return {}


func get_biome(biome_id: String) -> Dictionary:
	return biomes.get(biome_id, {})


func get_all_biomes() -> Array[Dictionary]:
	return _ordered_items(biomes, _biome_order)


func get_fish(species_id: String) -> Dictionary:
	return fish.get(species_id, {})


func get_all_fish() -> Array[Dictionary]:
	return _ordered_items(fish, _fish_order)


func get_all_fish_ids_sorted() -> Array[String]:
	var ids: Array[String] = _fish_order.duplicate()
	ids.sort()
	return ids


func get_pole(pole_id: String) -> Dictionary:
	return poles.get(pole_id, {})


func get_all_poles() -> Array[Dictionary]:
	return _ordered_items(poles, _pole_order)


func get_bait(bait_id: String) -> Dictionary:
	return baits.get(bait_id, {})


func get_all_baits() -> Array[Dictionary]:
	return _ordered_items(baits, _bait_order)


func get_bobber(bobber_id: String) -> Dictionary:
	return bobbers.get(bobber_id, {})


func get_all_bobbers() -> Array[Dictionary]:
	return _ordered_items(bobbers, _bobber_order)


func get_avatar(avatar_id: String) -> Dictionary:
	return avatars.get(avatar_id, {})


func get_all_avatars() -> Array[Dictionary]:
	return _ordered_items(avatars, _avatar_order)


func get_starter_avatars() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for avatar_id: String in _avatar_order:
		var entry: Dictionary = avatars[avatar_id]
		if bool(entry.get("is_starter", false)):
			result.append(entry)
	return result


func get_cosmetic(cosmetic_id: String) -> Dictionary:
	return cosmetics.get(cosmetic_id, {})


func get_all_cosmetics() -> Array[Dictionary]:
	return _ordered_items(cosmetics, _cosmetic_order)


func get_cosmetics_by_slot(slot: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for cosmetic_id: String in _cosmetic_order:
		var entry: Dictionary = cosmetics[cosmetic_id]
		if String(entry.get("slot", "")) == slot:
			result.append(entry)
	return result


func get_achievement(achievement_id: String) -> Dictionary:
	return achievements.get(achievement_id, {})


func get_all_achievements() -> Array[Dictionary]:
	return _ordered_items(achievements, _achievement_order)


## Filters species eligible for the given biome, season, time_of_day, and weather.
func filter_eligible_fish(
	biome_id: String,
	season: String,
	time_of_day: String,
	weather: String
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for species_id: String in _fish_order:
		var entry: Dictionary = fish[species_id]
		if not _array_contains_string(entry.get("biomes", []), biome_id):
			continue
		if not _array_contains_string(entry.get("seasons", []), season):
			continue
		if not _array_contains_string(entry.get("times", []), time_of_day):
			continue
		if not _array_contains_string(entry.get("weathers", []), weather):
			continue
		result.append(entry)
	return result


## Returns fish filtered by optional biome, season, and rarity (empty string = any).
func filter_fish_for_dex(biome_id: String = "", season: String = "", rarity: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for species_id: String in _fish_order:
		var entry: Dictionary = fish[species_id]
		if biome_id != "" and not _array_contains_string(entry.get("biomes", []), biome_id):
			continue
		if season != "" and not _array_contains_string(entry.get("seasons", []), season):
			continue
		if rarity != "" and String(entry.get("rarity", "")) != rarity:
			continue
		result.append(entry)
	return result


## Generic item lookup by item_type ("pole", "bait", "bobber", "avatar", "cosmetic", "biome").
func get_item(item_type: String, item_id: String) -> Dictionary:
	match item_type:
		"pole":
			return get_pole(item_id)
		"bait":
			return get_bait(item_id)
		"bobber":
			return get_bobber(item_id)
		"avatar":
			return get_avatar(item_id)
		"cosmetic":
			return get_cosmetic(item_id)
		"biome":
			return get_biome(item_id)
		_:
			return {}


## Returns market-purchasable items for a given type, strictly excluding achievement-exclusive items (FR-ACH-003).
func get_market_items(item_type: String) -> Array[Dictionary]:
	var source: Array[Dictionary] = []
	match item_type:
		"pole":
			source = get_all_poles()
		"bait":
			source = get_all_baits()
		"bobber":
			source = get_all_bobbers()
		"avatar":
			source = get_all_avatars()
		"cosmetic":
			source = get_all_cosmetics()
		"biome":
			source = get_all_biomes()
		_:
			return []

	var result: Array[Dictionary] = []
	for entry: Dictionary in source:
		if bool(entry.get("is_achievement_exclusive", false)):
			continue
		if bool(entry.get("is_starter", false)):
			continue
		if bool(entry.get("unlocked_default", false)):
			continue
		result.append(entry)
	return result


func _index_array(items: Variant, target_dict: Dictionary, order_list: Array[String]) -> void:
	if not (items is Array):
		return
	for raw_item: Variant in items as Array:
		if not (raw_item is Dictionary):
			continue
		var item: Dictionary = (raw_item as Dictionary).duplicate(true)
		var item_id: String = String(item.get("id", ""))
		if item_id == "":
			continue
		target_dict[item_id] = item
		order_list.append(item_id)


func _ordered_items(target_dict: Dictionary, order_list: Array[String]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item_id: String in order_list:
		if target_dict.has(item_id):
			result.append(target_dict[item_id])
	return result


func _array_contains_string(arr: Variant, needle: String) -> bool:
	if not (arr is Array):
		return false
	for item: Variant in arr as Array:
		if String(item) == needle:
			return true
	return false


func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("ContentDB: missing JSON file at %s" % path)
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("ContentDB: unable to open JSON file at %s" % path)
		return {}
	var raw_text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw_text)
	if parsed is Dictionary:
		return parsed as Dictionary
	push_error("ContentDB: invalid JSON root in %s (expected Dictionary)" % path)
	return {}
