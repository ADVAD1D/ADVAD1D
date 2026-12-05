extends Node
## Steam service, through the GodotSteam GDExtension (addons/godotsteam, v4.24, Steamworks
## SDK 1.65). Desktop only: on web and phones, or when the extension isn't loaded or Steam
## isn't running, it does nothing and is_active() stays false, so the rest of the game never
## has to check the platform. The `Steam` singleton is looked up at runtime
## (Engine.get_singleton) instead of named in code, otherwise this script would fail to parse
## on the builds without the extension (same trick as the Discord autoload).
##
## Once Steam starts it:
## - runs Steam's callbacks every frame (also while paused);
## - pauses the game when the Steam overlay opens during gameplay, like the pause key;
## - sends every unlocked achievement to Steam. AchievementManager stays the source of
##   truth, and each achievement's `id` is its API name in Steamworks.
##
## App ID: 480 is Spacewar, Valve's test app, until ADVAD has its own (Steam Direct). With
## 480, Steam only starts in debug builds (editor, debug exports), so a release build never
## shows players as "playing Spacewar". Spacewar has its own achievements, so only the ones in
## TEST_ACHIEVEMENTS are sent, under a Spacewar API name, to try the triggers end to end, and
## only while GameManager.test_steam_enable is on.

## Emitted when the Steam overlay opens or closes.
signal overlay_toggled(active: bool)

## ADVAD's App ID in Steamworks. Change it here once Steam Direct gives you one.
const APP_ID: int = 480
## Valve's test app (Spacewar), open to every developer for testing.
const TEST_APP_ID: int = 480
## Custom feature of the Steam export preset (Features > Custom: steam). Only that build
## relaunches itself through Steam when opened outside it; other desktop builds (itch.io)
## keep working without Steam.
const STEAM_BUILD_FEATURE: String = "steam"
## k_ESteamAPIInitResult_OK: steamInitEx()'s `status` when Steam started.
const INIT_RESULT_OK: int = 0
## k_EResultOK, the `result` of Steam's callbacks.
const RESULT_OK: int = 1
## Test mode only (APP_ID 480): ADVAD achievement id -> Spacewar achievement it is sent as,
## so the whole path (trigger in game -> AchievementManager -> Steam) can be tried before
## ADVAD has its own App ID. Sent only while GameManager.test_steam_enable is on; ignored with
## the real ID. clear_test_achievements() resets them.
const TEST_ACHIEVEMENTS: Dictionary = {
	"death_arena_code": "ACH_WIN_ONE_GAME", # chat console code 6e9QhPsPapmHPv
	"saw_breaker": "ACH_WIN_100_GAMES", # destroy 5 saws
	"arena_1_clear": "ACH_TRAVEL_FAR_ACCUM", # win arena 1
	"arena_2_reached": "ACH_TRAVEL_FAR_SINGLE", # reach arena 2 (game started from the splash)
}

var _steam: Object = null
var _active: bool = false
var _sent_achievements: Dictionary = {} # String -> true, accepted by Steam this session
var _warned_achievements: Dictionary = {} # String -> true, missing in Steamworks (logged once)
var _store_queued: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	if OS.has_feature("web") or OS.has_feature("mobile") or GameManager.mobile_mode_active \
			or GameManager.force_web_mode or not Engine.has_singleton("Steam"):
		return
	if APP_ID == TEST_APP_ID and not OS.is_debug_build():
		_log_message("Steam: test App ID (480) in a release build, not starting")
		return
	_steam = Engine.get_singleton("Steam")
	if APP_ID != TEST_APP_ID and OS.has_feature(STEAM_BUILD_FEATURE) \
			and _steam.restartAppIfNecessary(APP_ID):
		# Opened outside Steam: Steam launches the game again and this copy closes.
		get_tree().quit()
		return
	# The App ID argument also sets SteamAppId / SteamGameId, so no steam_appid.txt is needed.
	var result: Dictionary = _steam.steamInitEx(APP_ID, false)
	if int(result.get("status", -1)) != INIT_RESULT_OK:
		_log_message(["Steam not started:", result.get("verbal", "")])
		return
	_active = true
	set_process(true)
	_steam.connect("overlay_toggled", _on_overlay_toggled)
	_log_message(["Steam started, App ID", APP_ID, "user", _steam.getPersonaName()])
	_steam.connect("user_stats_received", _on_user_stats_received)
	_steam.connect("user_achievement_stored", _on_user_achievement_stored)
	AchievementManager.progress_changed.connect(_send_unlocked_achievements)
	_send_unlocked_achievements()


func _process(_delta: float) -> void:
	_steam.run_callbacks()


## True while Steam is running for this game (false on web, phones and without Steam).
func is_active() -> bool:
	return _active


## The player's Steam name, or "" without Steam.
func get_persona_name() -> String:
	return str(_steam.getPersonaName()) if _active else ""


# --- Overlay -------------------------------------------------------------------

func _on_overlay_toggled(active: bool, _user_initiated: bool, _app_id: int) -> void:
	overlay_toggled.emit(active)
	# Steam asks games to pause behind the overlay. Same rule as the pause key.
	if active and GameManager.can_pause and not get_tree().paused and _in_gameplay():
		GameManager.toggle_pause()


func _in_gameplay() -> bool:
	var scene: Node = get_tree().current_scene
	return scene != null and scene.is_in_group(CursorManager.GAMEPLAY_GROUP)


# --- Achievements ----------------------------------------------------------------

## Sends every unlocked achievement Steam hasn't accepted yet this session. Runs on every
## progress change, so it also catches the ones AchievementManager unlocks quietly (a loaded
## save, raise_stat(quiet)), which don't emit achievement_unlocked. One that Steam refuses
## (no achievement with that API name in Steamworks yet) is tried again next time.
func _send_unlocked_achievements() -> void:
	var sent_any: bool = false
	for achievement in AchievementManager.achievements:
		var id: String = String(achievement.id)
		if _sent_achievements.has(id) or not AchievementManager.is_unlocked(achievement.id):
			continue
		var api_name: String = _api_name(id)
		if api_name == "":
			continue
		if _steam.setAchievement(api_name):
			_sent_achievements[id] = true
			sent_any = true
			_log_message(["Steam achievement set:", api_name, "(" + id + ")"])
		elif not _warned_achievements.has(id):
			_warned_achievements[id] = true
			_log_message(["Steam refused achievement", api_name, "(no such API name?)"])
	if sent_any:
		_queue_store()


## The achievement's API name in Steamworks: its id, or in test mode its Spacewar stand-in
## from TEST_ACHIEVEMENTS, only with GameManager.test_steam_enable ("" = not sent). Read on
## every call, so turning the flag on while playing sends them at the next progress change.
func _api_name(id: String) -> String:
	if APP_ID == TEST_APP_ID:
		return TEST_ACHIEVEMENTS.get(id, "") if GameManager.test_steam_enable else ""
	return id


## Test mode only: clears on Steam the Spacewar achievements used by TEST_ACHIEVEMENTS, so
## the triggers can be tried again. Local progress is AchievementManager's.
func clear_test_achievements() -> void:
	if not _active or APP_ID != TEST_APP_ID:
		return
	for api_name in TEST_ACHIEVEMENTS.values():
		_steam.clearAchievement(api_name)
	_sent_achievements.clear()
	_warned_achievements.clear()
	_queue_store()
	_log_message("Steam test achievements cleared")


## Steam's confirmation that an achievement was saved on its side.
func _on_user_achievement_stored(_game_id: int, _group_achieve: bool, achievement_name: String,
		_current_progress: int, _max_progress: int) -> void:
	_log_message(["Steam stored achievement:", achievement_name])


## Steam loads the player's stats after starting; achievements refused before that go now.
func _on_user_stats_received(game_id: int, result: int, _user_id: int) -> void:
	if game_id == APP_ID and result == RESULT_OK:
		_send_unlocked_achievements()


## One storeStats() per frame at most, however many achievements were set in it.
func _queue_store() -> void:
	if _store_queued:
		return
	_store_queued = true
	_store_stats.call_deferred()


func _store_stats() -> void:
	_store_queued = false
	if _active:
		_steam.storeStats()


func _log_message(message) -> void:
	if GameManager.is_debug_text == true:
		var final_string: String = ""
		if typeof(message) == TYPE_ARRAY:
			for arg in message:
				final_string += str(arg) + " "
			final_string = final_string.strip_edges()
		else:
			final_string = str(message)
		print_rich("[color=yellow][DEV LOG][/color] " + final_string)
