class_name Repository
extends RefCounted
## Abstract persistence interface (NFR-ARCH-004).
## Gameplay and UI layers must talk only through this contract.


func init_db() -> bool:
	push_error("Repository.init_db() must be overridden")
	return false


func save_all(_player_state: PlayerState, _world_clock: WorldClock) -> bool:
	push_error("Repository.save_all() must be overridden")
	return false


func load_all(_player_state: PlayerState, _world_clock: WorldClock) -> bool:
	push_error("Repository.load_all() must be overridden")
	return false


func reset_all() -> bool:
	push_error("Repository.reset_all() must be overridden")
	return false


func close() -> void:
	pass


func get_backend_name() -> String:
	return "abstract"
