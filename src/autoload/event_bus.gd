extends Node
## Global typed signal bus for decoupled UI <-> backend communication.
## Autoload singleton name: EventBus

signal cast_started(cast_quality: float)
signal bite_triggered(catch_info: Dictionary)
signal fight_started(catch_info: Dictionary)
signal fish_caught(result: Dictionary)
signal fish_escaped(reason: String, bait_consumed: bool)
signal coins_changed(new_coins: int)
signal xp_changed(new_xp: int, required_xp: int, level: int)
signal level_up(new_level: int)
signal inventory_changed()
signal loadout_changed(slot_key: String, item_id: String)
signal world_time_changed(snapshot: Dictionary)
signal achievement_unlocked(achievement: Dictionary)
signal biome_changed(biome_id: String)
signal settings_changed(settings: Dictionary)
signal toast_requested(message: String, kind: String)
signal navigate_requested(route: String)

# Phase 2 Online, Community & Monetization signals
signal account_linked(account_id: String, friend_code: String)
signal friends_updated()
signal gifts_updated()
signal trades_updated()
signal leaderboard_updated(scope: String, metric: String)
signal ad_reward_granted(reward_type: String, amount: int)
