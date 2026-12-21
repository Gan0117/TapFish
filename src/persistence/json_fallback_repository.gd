class_name JsonFallbackRepository
extends Repository
## Atomic JSON file repository fallback used when godot-sqlite GDExtension is unavailable.
## Writes to a temp file and renames to prevent save corruption.

const DEFAULT_SAVE_PATH: String = "user://tapfish_save_fallback.json"
const SCHEMA_VERSION: int = 3

var _save_path: String
var _initialized: bool = false


func _init(save_path: String = DEFAULT_SAVE_PATH) -> void:
	_save_path = save_path


func init_db() -> bool:
	_initialized = true
	return true


func save_all(player_state: PlayerState, world_clock: WorldClock) -> bool:
	if not _initialized:
		init_db()
	var payload: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"player_state": player_state.to_dict(),
		"world_state": world_clock.to_dict(),
	}
	var json_text: String = JSON.stringify(payload, "\t")
	var tmp_path: String = _save_path + ".tmp"

	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("JsonFallbackRepository: failed to open temp save file %s" % tmp_path)
		return false
	file.store_string(json_text)
	file.flush()
	file.close()

	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_dst: String = ProjectSettings.globalize_path(_save_path)
	var err: Error = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if err != OK:
		# On Windows, rename can fail if destination exists; remove destination first.
		if FileAccess.file_exists(_save_path):
			DirAccess.remove_absolute(abs_dst)
		err = DirAccess.rename_absolute(abs_tmp, abs_dst)
		if err != OK:
			push_error("JsonFallbackRepository: failed to commit save file (%s)" % error_string(err))
			return false
	return true


func load_all(player_state: PlayerState, world_clock: WorldClock) -> bool:
	if not _initialized:
		init_db()
	if not FileAccess.file_exists(_save_path):
		return false
	var file: FileAccess = FileAccess.open(_save_path, FileAccess.READ)
	if file == null:
		return false
	var raw_text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_error("JsonFallbackRepository: corrupted save JSON at %s" % _save_path)
		return false
	var data: Dictionary = parsed as Dictionary
	var p_data: Variant = data.get("player_state", {})
	if p_data is Dictionary:
		player_state.from_dict(p_data as Dictionary)
	var w_data: Variant = data.get("world_state", {})
	if w_data is Dictionary:
		world_clock.from_dict(w_data as Dictionary)
	return true


func reset_all() -> bool:
	if FileAccess.file_exists(_save_path):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(_save_path))
		return err == OK
	return true


func close() -> void:
	_initialized = false


func get_backend_name() -> String:
	return "json_fallback"
