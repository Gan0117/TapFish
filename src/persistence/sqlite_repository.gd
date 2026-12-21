class_name SQLiteRepository
extends Repository
## SQLite persistence implementation using godot-sqlite GDExtension (NFR-DATA-001..004).
## Runs numbered forward-only migrations tracked in schema_version and wraps saves in transactions.
## Automatically falls back to JsonFallbackRepository if the native SQLite class is unavailable.

const DEFAULT_DB_PATH: String = "user://tapfish.db"
const MIGRATIONS: Array[Dictionary] = [
	{
		"version": 1,
		"path": "res://src/persistence/migrations/migration_001_init.sql",
	},
	{
		"version": 2,
		"path": "res://src/persistence/migrations/migration_002_phase1b.sql",
	},
	{
		"version": 3,
		"path": "res://src/persistence/migrations/migration_003_phase2.sql",
	},
]

var _db_path: String
var _db: Object = null
var _using_fallback: bool = false
var _fallback: JsonFallbackRepository = null
var _last_error: String = ""


func _init(db_path: String = DEFAULT_DB_PATH, fallback_path: String = JsonFallbackRepository.DEFAULT_SAVE_PATH) -> void:
	_db_path = db_path
	_fallback = JsonFallbackRepository.new(fallback_path)


static func is_sqlite_available() -> bool:
	return ClassDB.class_exists("SQLite")


func is_using_fallback() -> bool:
	return _using_fallback


func get_last_error() -> String:
	return _last_error


func get_backend_name() -> String:
	return "json_fallback" if _using_fallback else "sqlite"


func init_db() -> bool:
	if _db != null:
		return true
	if not is_sqlite_available():
		_using_fallback = true
		_last_error = "SQLite GDExtension class not registered; using JsonFallbackRepository"
		push_warning("SQLiteRepository: %s" % _last_error)
		return _fallback.init_db()

	var instance: Object = ClassDB.instantiate("SQLite")
	if instance == null:
		_using_fallback = true
		_last_error = "ClassDB.instantiate('SQLite') returned null; using JsonFallbackRepository"
		push_warning("SQLiteRepository: %s" % _last_error)
		return _fallback.init_db()

	_db = instance
	_db.set("path", _db_path)
	var opened: bool = bool(_db.call("open_db"))
	if not opened:
		_last_error = "Failed to open SQLite DB at %s" % _db_path
		push_error("SQLiteRepository: %s" % _last_error)
		_db = null
		_using_fallback = true
		return _fallback.init_db()

	_using_fallback = false
	return _run_migrations()


func _run_migrations() -> bool:
	if not _exec("CREATE TABLE IF NOT EXISTS schema_version (version INTEGER PRIMARY KEY, applied_at TEXT NOT NULL);"):
		return false

	var applied_version: int = _get_current_schema_version()
	for migration: Dictionary in MIGRATIONS:
		var version: int = int(migration.get("version", 0))
		if version <= applied_version:
			continue
		var sql_path: String = String(migration.get("path", ""))
		var sql_text: String = _read_text_file(sql_path)
		if sql_text == "":
			_last_error = "Migration file empty or missing: %s" % sql_path
			push_error("SQLiteRepository: %s" % _last_error)
			return false

		if not _exec("BEGIN TRANSACTION;"):
			return false

		var ok: bool = true
		for stmt: String in _split_sql_statements(sql_text):
			if not _exec(stmt + ";"):
				ok = false
				break

		if ok:
			var ts: String = "migration_v%d" % version
			ok = _exec(
				"INSERT OR REPLACE INTO schema_version (version, applied_at) VALUES (%d, '%s');" % [version, _sql_escape(ts)]
			)

		if ok:
			if not _exec("COMMIT;"):
				_exec("ROLLBACK;")
				return false
		else:
			_exec("ROLLBACK;")
			return false

	return true


func _get_current_schema_version() -> int:
	if _db == null:
		return 0
	var ok: bool = bool(_db.call("query", "SELECT COALESCE(MAX(version), 0) AS max_ver FROM schema_version;"))
	if not ok:
		return 0
	var rows: Variant = _db.get("query_result")
	if rows is Array and not (rows as Array).is_empty():
		var first: Variant = (rows as Array)[0]
		if first is Dictionary:
			return int((first as Dictionary).get("max_ver", 0))
	return 0


func save_all(player_state: PlayerState, world_clock: WorldClock) -> bool:
	if _db == null and not _using_fallback:
		if not init_db():
			return false
	if _using_fallback:
		return _fallback.save_all(player_state, world_clock)

	var pid: String = _sql_escape(player_state.player_id)
	var ok: bool = _exec("BEGIN TRANSACTION;")
	if not ok:
		return false

	# 1. player_profile
	var unlocked_biomes_json: String = _sql_escape(JSON.stringify(player_state.unlocked_biomes))
	ok = ok and _exec(
		"INSERT OR REPLACE INTO player_profile "
		+ "(player_id, display_name, coins, xp, level, total_catches, rare_catches, legendary_catches, "
		+ "age_verified, birth_year, under_13_blocked, unlocked_biomes_json, "
		+ "account_linked, account_id, friend_code) VALUES "
		+ "('%s', '%s', %d, %d, %d, %d, %d, %d, %d, %d, %d, '%s', %d, '%s', '%s');" % [
			pid,
			_sql_escape(player_state.display_name),
			player_state.coins,
			player_state.xp,
			player_state.level,
			player_state.total_catches,
			player_state.rare_catches,
			player_state.legendary_catches,
			1 if player_state.age_verified else 0,
			player_state.birth_year,
			1 if player_state.under_13_blocked else 0,
			unlocked_biomes_json,
			1 if player_state.account_linked else 0,
			_sql_escape(player_state.account_id),
			_sql_escape(player_state.friend_code),
		]
	)

	# 2. player_settings
	var s: Dictionary = player_state.settings
	ok = ok and _exec(
		"INSERT OR REPLACE INTO player_settings "
		+ "(player_id, music_vol, sfx_vol, haptics_enabled, language, tutorial_completed, starter_selected) VALUES "
		+ "('%s', %f, %f, %d, '%s', %d, %d);" % [
			pid,
			float(s.get("music_vol", 0.7)),
			float(s.get("sfx_vol", 0.85)),
			1 if bool(s.get("haptics_enabled", true)) else 0,
			_sql_escape(String(s.get("language", "en"))),
			1 if player_state.tutorial_completed else 0,
			1 if player_state.starter_selected else 0,
		]
	)

	# 3. inventory (replace rows for this player atomically)
	ok = ok and _exec("DELETE FROM inventory WHERE player_id = '%s';" % pid)
	for row_idx: int in range(player_state.inventory.size()):
		if not ok:
			break
		var row: Dictionary = player_state.inventory[row_idx]
		var species_id: String = _sql_escape(String(row.get("species_id", "")))
		var size_str: String = _sql_escape(String(row.get("size", "small")))
		var is_fav: int = 1 if bool(row.get("is_favorite", false)) else 0
		var is_trd: int = 1 if bool(row.get("is_tradeable", false)) else 0
		var row_id: String = _sql_escape("%s:%s:%s:%d:%d" % [player_state.player_id, species_id, size_str, is_trd, row_idx])
		ok = ok and _exec(
			"INSERT INTO inventory (id, player_id, species_id, size, count, is_favorite, is_tradeable) VALUES "
			+ "('%s', '%s', '%s', '%s', %d, %d, %d);" % [
				row_id,
				pid,
				species_id,
				size_str,
				int(row.get("count", 0)),
				is_fav,
				is_trd,
			]
		)

	# 4. fishdex_entry
	ok = ok and _exec("DELETE FROM fishdex_entry WHERE player_id = '%s';" % pid)
	for species_key: Variant in player_state.fishdex_entries.keys():
		if not ok:
			break
		var entry: Dictionary = player_state.fishdex_entries[species_key]
		var sizes_json: String = _sql_escape(JSON.stringify(entry.get("sizes_caught", [])))
		ok = ok and _exec(
			"INSERT INTO fishdex_entry (player_id, species_id, first_caught_at, total_caught, best_size, sizes_caught) VALUES "
			+ "('%s', '%s', '%s', %d, '%s', '%s');" % [
				pid,
				_sql_escape(String(species_key)),
				_sql_escape(String(entry.get("first_caught_at", ""))),
				int(entry.get("total_caught", 0)),
				_sql_escape(String(entry.get("best_size", "small"))),
				sizes_json,
			]
		)

	# 5. owned_item
	ok = ok and _exec("DELETE FROM owned_item WHERE player_id = '%s';" % pid)
	for item_key: Variant in player_state.owned_items.keys():
		if not ok:
			break
		var item: Dictionary = player_state.owned_items[item_key]
		ok = ok and _exec(
			"INSERT INTO owned_item (player_id, item_type, item_id, quantity, acquired_from) VALUES "
			+ "('%s', '%s', '%s', %d, '%s');" % [
				pid,
				_sql_escape(String(item.get("item_type", ""))),
				_sql_escape(String(item.get("item_id", ""))),
				int(item.get("quantity", 0)),
				_sql_escape(String(item.get("acquired_from", "market"))),
			]
		)

	# 6. equipped_loadout
	var lo: Dictionary = player_state.equipped_loadout
	ok = ok and _exec(
		"INSERT OR REPLACE INTO equipped_loadout "
		+ "(player_id, biome_id, pole_id, bait_id, bobber_id, animal_id, hat_id, outfit_id, accessory_id) VALUES "
		+ "('%s', '%s', '%s', '%s', '%s', '%s', '%s', '%s', '%s');" % [
			pid,
			_sql_escape(String(lo.get("biome_id", "biome_pond"))),
			_sql_escape(String(lo.get("pole_id", "pole_wooden"))),
			_sql_escape(String(lo.get("bait_id", ""))),
			_sql_escape(String(lo.get("bobber_id", "bobber_cork"))),
			_sql_escape(String(lo.get("animal_id", "animal_cat"))),
			_sql_escape(String(lo.get("hat_id", ""))),
			_sql_escape(String(lo.get("outfit_id", ""))),
			_sql_escape(String(lo.get("accessory_id", ""))),
		]
	)

	# 7. achievement_progress
	ok = ok and _exec("DELETE FROM achievement_progress WHERE player_id = '%s';" % pid)
	for ach_key: Variant in player_state.achievement_progress.keys():
		if not ok:
			break
		var ach: Dictionary = player_state.achievement_progress[ach_key]
		ok = ok and _exec(
			"INSERT INTO achievement_progress (player_id, achievement_id, unlocked, unlocked_at, progress) VALUES "
			+ "('%s', '%s', %d, '%s', %d);" % [
				pid,
				_sql_escape(String(ach_key)),
				1 if bool(ach.get("unlocked", false)) else 0,
				_sql_escape(String(ach.get("unlocked_at", ""))),
				int(ach.get("progress", 0)),
			]
		)

	# 8. world_state
	ok = ok and _exec(
		"INSERT OR REPLACE INTO world_state "
		+ "(player_id, day, season, season_index, hour, minute, weather, hours_since_weather_change) VALUES "
		+ "('%s', %d, '%s', %d, %d, %f, '%s', %d);" % [
			pid,
			world_clock.day,
			_sql_escape(world_clock.get_season()),
			world_clock.season_index,
			world_clock.hour,
			world_clock.minute,
			_sql_escape(world_clock.weather),
			world_clock.hours_since_weather_change,
		]
	)

	if ok:
		if not _exec("COMMIT;"):
			_exec("ROLLBACK;")
			return false
		return true

	_exec("ROLLBACK;")
	return false


func load_all(player_state: PlayerState, world_clock: WorldClock) -> bool:
	if _db == null and not _using_fallback:
		if not init_db():
			return false
	if _using_fallback:
		return _fallback.load_all(player_state, world_clock)

	var pid: String = _sql_escape(player_state.player_id)
	var profile_rows: Array = _select("SELECT * FROM player_profile WHERE player_id = '%s' LIMIT 1;" % pid)
	if profile_rows.is_empty():
		return false

	var p_row: Dictionary = profile_rows[0] as Dictionary
	var unlocked_raw: Variant = JSON.parse_string(String(p_row.get("unlocked_biomes_json", "[\"biome_pond\"]")))
	var unlocked_list: Array = unlocked_raw as Array if unlocked_raw is Array else ["biome_pond"]

	var assembled: Dictionary = {
		"player_profile": {
			"player_id": String(p_row.get("player_id", "local_player")),
			"display_name": String(p_row.get("display_name", "Angler")),
			"coins": int(p_row.get("coins", 0)),
			"xp": int(p_row.get("xp", 0)),
			"level": int(p_row.get("level", 1)),
			"total_catches": int(p_row.get("total_catches", 0)),
			"rare_catches": int(p_row.get("rare_catches", 0)),
			"legendary_catches": int(p_row.get("legendary_catches", 0)),
			"age_verified": int(p_row.get("age_verified", 0)) == 1,
			"birth_year": int(p_row.get("birth_year", 0)),
			"under_13_blocked": int(p_row.get("under_13_blocked", 0)) == 1,
			"account_linked": int(p_row.get("account_linked", 0)) == 1,
			"account_id": String(p_row.get("account_id", "")),
			"friend_code": String(p_row.get("friend_code", "")),
			"unlocked_biomes": unlocked_list,
		},
		"player_settings": {},
		"inventory": [],
		"fishdex_entries": {},
		"owned_items": {},
		"equipped_loadout": {},
		"achievement_progress": {},
	}

	var s_rows: Array = _select("SELECT * FROM player_settings WHERE player_id = '%s' LIMIT 1;" % pid)
	if not s_rows.is_empty():
		var sr: Dictionary = s_rows[0] as Dictionary
		assembled["player_settings"] = {
			"music_vol": float(sr.get("music_vol", 0.7)),
			"sfx_vol": float(sr.get("sfx_vol", 0.85)),
			"haptics_enabled": int(sr.get("haptics_enabled", 1)) == 1,
			"language": String(sr.get("language", "en")),
			"tutorial_completed": int(sr.get("tutorial_completed", 0)) == 1,
			"starter_selected": int(sr.get("starter_selected", 0)) == 1,
		}

	var inv_rows: Array = _select("SELECT * FROM inventory WHERE player_id = '%s';" % pid)
	var inv_list: Array[Dictionary] = []
	for r_var: Variant in inv_rows:
		var r: Dictionary = r_var as Dictionary
		inv_list.append({
			"species_id": String(r.get("species_id", "")),
			"size": String(r.get("size", "small")),
			"count": int(r.get("count", 0)),
			"is_favorite": int(r.get("is_favorite", 0)) == 1,
			"is_tradeable": int(r.get("is_tradeable", 0)) == 1,
		})
	assembled["inventory"] = inv_list

	var dex_rows: Array = _select("SELECT * FROM fishdex_entry WHERE player_id = '%s';" % pid)
	var dex_map: Dictionary = {}
	for r_var: Variant in dex_rows:
		var r: Dictionary = r_var as Dictionary
		var sid: String = String(r.get("species_id", ""))
		var sizes_parsed: Variant = JSON.parse_string(String(r.get("sizes_caught", "[]")))
		var sizes_arr: Array = sizes_parsed as Array if sizes_parsed is Array else []
		dex_map[sid] = {
			"species_id": sid,
			"first_caught_at": String(r.get("first_caught_at", "")),
			"total_caught": int(r.get("total_caught", 0)),
			"best_size": String(r.get("best_size", "small")),
			"sizes_caught": sizes_arr,
		}
	assembled["fishdex_entries"] = dex_map

	var item_rows: Array = _select("SELECT * FROM owned_item WHERE player_id = '%s';" % pid)
	var item_map: Dictionary = {}
	for r_var: Variant in item_rows:
		var r: Dictionary = r_var as Dictionary
		var itype: String = String(r.get("item_type", ""))
		var iid: String = String(r.get("item_id", ""))
		item_map["%s:%s" % [itype, iid]] = {
			"item_type": itype,
			"item_id": iid,
			"quantity": int(r.get("quantity", 0)),
			"acquired_from": String(r.get("acquired_from", "market")),
		}
	assembled["owned_items"] = item_map

	var lo_rows: Array = _select("SELECT * FROM equipped_loadout WHERE player_id = '%s' LIMIT 1;" % pid)
	if not lo_rows.is_empty():
		var lr: Dictionary = lo_rows[0] as Dictionary
		assembled["equipped_loadout"] = {
			"biome_id": String(lr.get("biome_id", "biome_pond")),
			"pole_id": String(lr.get("pole_id", "pole_wooden")),
			"bait_id": String(lr.get("bait_id", "")),
			"bobber_id": String(lr.get("bobber_id", "bobber_cork")),
			"animal_id": String(lr.get("animal_id", "animal_cat")),
			"hat_id": String(lr.get("hat_id", "")),
			"outfit_id": String(lr.get("outfit_id", "")),
			"accessory_id": String(lr.get("accessory_id", "")),
		}

	var ach_rows: Array = _select("SELECT * FROM achievement_progress WHERE player_id = '%s';" % pid)
	var ach_map: Dictionary = {}
	for r_var: Variant in ach_rows:
		var r: Dictionary = r_var as Dictionary
		var aid: String = String(r.get("achievement_id", ""))
		ach_map[aid] = {
			"achievement_id": aid,
			"unlocked": int(r.get("unlocked", 0)) == 1,
			"unlocked_at": String(r.get("unlocked_at", "")),
			"progress": int(r.get("progress", 0)),
		}
	assembled["achievement_progress"] = ach_map

	player_state.from_dict(assembled)

	var w_rows: Array = _select("SELECT * FROM world_state WHERE player_id = '%s' LIMIT 1;" % pid)
	if not w_rows.is_empty():
		world_clock.from_dict(w_rows[0] as Dictionary)

	return true


func reset_all() -> bool:
	if _using_fallback:
		return _fallback.reset_all()
	if _db == null:
		return true
	var ok: bool = _exec("BEGIN TRANSACTION;")
	ok = ok and _exec("DELETE FROM achievement_progress;")
	ok = ok and _exec("DELETE FROM equipped_loadout;")
	ok = ok and _exec("DELETE FROM owned_item;")
	ok = ok and _exec("DELETE FROM fishdex_entry;")
	ok = ok and _exec("DELETE FROM inventory;")
	ok = ok and _exec("DELETE FROM player_settings;")
	ok = ok and _exec("DELETE FROM player_profile;")
	ok = ok and _exec("DELETE FROM world_state;")
	if ok:
		return _exec("COMMIT;")
	_exec("ROLLBACK;")
	return false


func close() -> void:
	if _using_fallback:
		_fallback.close()
		return
	if _db != null:
		_db.call("close_db")
		_db = null


func _exec(sql: String) -> bool:
	if _db == null:
		return false
	var ok: bool = bool(_db.call("query", sql))
	if not ok:
		_last_error = "SQL failed: %s" % sql
		push_error("SQLiteRepository: %s" % _last_error)
	return ok


func _select(sql: String) -> Array:
	if not _exec(sql):
		return []
	var rows: Variant = _db.get("query_result")
	if rows is Array:
		return rows as Array
	return []


func _sql_escape(value: String) -> String:
	return value.replace("'", "''")


func _read_text_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var content: String = file.get_as_text()
	file.close()
	return content


func _split_sql_statements(sql_text: String) -> Array[String]:
	var statements: Array[String] = []
	var lines: PackedStringArray = sql_text.split("\n")
	var cleaned_lines: PackedStringArray = []
	for line: String in lines:
		var trimmed: String = line.strip_edges()
		if trimmed.begins_with("--") or trimmed == "":
			continue
		cleaned_lines.append(line)
	var joined: String = "\n".join(cleaned_lines)
	for part: String in joined.split(";"):
		var stmt: String = part.strip_edges()
		if stmt != "":
			statements.append(stmt)
	return statements
