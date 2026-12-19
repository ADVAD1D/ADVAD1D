extends Node
## Arcade mode: an arena with no phase limit. A run lasts until the player dies or runs
## out of time, and then starts over from phase 1.
##
## Arena 1 is always playable; any other arena with a scene in get_arena_scene() is
## offered once the player has reached it in the main mode (GameManager.visited_arenas).
## Records (best score / best phase) are kept per arena.
##
## Phase length, score goal and difficulty past the last table phase are extrapolated by
## PhaseManager (see _get_phase_requirement / _get_phase_duration / apply_difficulty).
## This autoload keeps the run itself:
## - Run score: every point the arena gives (GameManager.points_added) times the multiplier.
## - Multiplier: chaining kills (each one less than combo_window apart) raises it one step
##   every kills_per_step kills, up to max_multiplier. Letting the combo run out resets it.
## - Diamonds: every points_per_diamond run points pay one diamond into CurrencyManager,
##   right away, so dying never takes back what was earned.
## The phase goal still uses the raw GameManager.score, so the multiplier never makes a
## phase shorter: it only pays more.

signal run_score_changed(run_score: int)
signal multiplier_changed(multiplier: int)
signal diamonds_earned(amount: int, run_diamonds: int)
signal run_started
signal run_ended(results: Dictionary)
signal skill_upgraded(skill_id: StringName, new_level: int)

const SAVE_PATH: String = "user://arcade.json"
## Arena indices that have an arcade scene (see get_arena_scene_path), in menu order.
const ARCADE_ARENAS: Array[int] = [0, 1, 2, 3]
## Scene paths by arena index. Kept as paths instead of PackedScene exports so the menu
## and arenas don't form circular references and no arena stays pinned in RAM at boot.
const ARENA_SCENE_PATHS: Dictionary = {
	0: "res://Scenes/main.tscn",
	1: "res://Scenes/arena2.tscn",
	2: "res://Scenes/arena3.tscn",
	3: "res://Scenes/arena4.tscn",
}
## Main menu preview of each arcade arena: path to its background texture, loaded on demand
## (arena 4 is drawn by a shader, so its preview is a picture made for it, 400x280)...
const ARENA_PREVIEW_PATHS: Dictionary = {
	0: "res://Assets/Sprites/gauntletdefinitivo5.png",
	1: "res://Assets/Sprites/arena2.png",
	2: "res://Assets/Sprites/arena3.png",
	3: "res://Assets/Sprites/arena4_preview.svg",
}
## ...cropped to the room at the top of the texture (both backgrounds are 400x600).
const PREVIEW_REGION: Rect2i = Rect2i(0, 0, 400, 280)

## Arcade-only roguelike skill catalog (offered every 5 cleared phases).
## Upgrades persist across deaths within the same arcade session and reset when leaving arcade.
const ALLY_SAW_RATE_STEP: float = 0.08
const ALLY_SAW_MIN_RATE: float = 0.14
const SHIELD_DURATION_STEP: float = 2.0
const TIMEWARP_DURATION_STEP: float = 1.0
const SCANNER_RADIUS_STEP: float = 100.0
## Every 5-phase checkpoint reached in Arcade increases enemy score drops by +25%.
const CHECKPOINT_PHASE_STEP: int = 5
const CHECKPOINT_SCORE_BONUS_PER_STEP: float = 0.25

const ARCADE_SKILLS: Array[Dictionary] = [
	{
		"id": &"ally_saw",
		"title": "ALLY SAW",
		"stat_label": "FIRE RATE",
		"icon_path": "res://Assets/Sprites/Arcade/Skills/icon_ally_saw.png",
		"spawner_name": "PowerUp1Spawner",
		"max_level": 4,
		"costs": [15, 30, 50, 75],
	},
	{
		"id": &"shield",
		"title": "LASER SHIELD",
		"stat_label": "DURATION",
		"icon_path": "res://Assets/Sprites/Arcade/Skills/icon_laser_shield.png",
		"spawner_name": "LaserShieldSpawner",
		"max_level": 4,
		"costs": [15, 30, 50, 75],
	},
	{
		"id": &"timewarp",
		"title": "TIMEWARP",
		"stat_label": "DURATION",
		"icon_path": "res://Assets/Sprites/Arcade/Skills/icon_timewarp.png",
		"spawner_name": "TimeSlowSpawner",
		"max_level": 4,
		"costs": [15, 30, 50, 75],
	},
	{
		"id": &"quad_laser",
		"title": "QUAD LASER",
		"stat_label": "BEAMS",
		"icon_path": "res://Assets/Sprites/Arcade/Skills/icon_quad_laser.png",
		"spawner_name": "QuadLaserSpawner",
		"max_level": 2,
		"costs": [25, 55],
	},
	{
		"id": &"triple_shot",
		"title": "TRIPLE SHOT",
		"stat_label": "LASERS",
		"icon_path": "res://Assets/Sprites/Arcade/Skills/icon_triple_shot.png",
		"spawner_name": "TripleShotSpawner",
		"max_level": 3,
		"costs": [20, 40, 70],
	},
	{
		"id": &"scanner",
		"title": "SCANNER",
		"stat_label": "SCAN RADIUS",
		"icon_path": "res://Assets/Sprites/Arcade/Skills/icon_scanner.png",
		"spawner_name": "ScannerSpawner",
		"max_level": 4,
		"costs": [15, 30, 50, 75],
	},
]

# --- Tuning ---------------------------------------------------------------------
## Seconds a kill keeps the combo alive.
var combo_window: float = 2.5
## Chained kills needed for each multiplier step.
var kills_per_step: int = 5
var max_multiplier: int = 8
## Clearing phase N pays N * phase_clear_bonus base points (times the multiplier).
var phase_clear_bonus: int = 250
## Run points that pay one diamond.
var points_per_diamond: int = 1000

# --- Current run ------------------------------------------------------------------
## Arena of the current (or last) run. Also the one the menu's arena picker focuses first.
var arena_index: int = 0
var run_score: int = 0
var multiplier: int = 1
var chain: int = 0
var combo_time_left: float = 0.0
var current_phase: int = 0
var run_diamonds: int = 0

# --- Records ----------------------------------------------------------------------
## Per arena: {arena_index: {"best_score": int, "best_phase": int}}.
var records: Dictionary = {}

## Results of the run that just ended. The HUD shows them once after the reload.
var last_results: Dictionary = {}

## Roguelike skill levels bought during the current arcade session: {skill_id: int}.
## Kept across deaths/reloads so returning to high phases feels easier; cleared on leave_arcade()
## or when starting a fresh arcade session from the main menu.
var session_skills: Dictionary = {}
## Highest skill-menu checkpoint phase reached in this arcade session (1 before Phase 5,
## then 5, 10, 15...). Dying in Arcade respawns here instead of Phase 1.
var session_checkpoint_phase: int = 1
## Skill-menu phases already visited in this arcade session ({5: true, 10: true, ...}).
## Respawning on a checkpoint phase never re-opens its skill menu; the player must reach
## the next skill-menu phase (e.g. Phase 10) to upgrade again.
var session_menu_claimed_phases: Dictionary = {}

var _run_active: bool = false
## The run summary only shows after the first death of each arcade session.
var _summary_shown: bool = false


func _ready() -> void:
	GameManager.points_added.connect(_on_points_added)
	_load_records()


func _process(delta: float) -> void:
	# Pausable: the combo doesn't run out while the game is paused.
	if not _run_active or chain == 0:
		return
	combo_time_left -= delta
	if combo_time_left <= 0.0:
		_break_combo()


# --- Run lifecycle ------------------------------------------------------------------

## Called by the main menu, right before loading get_arena_scene_path(arena). An arena the
## player can't play yet falls back to arena 1.
func start_run(arena: int = 0) -> void:
	GameManager.reset_game_state()
	if not is_arena_available(arena):
		arena = 0
	arena_index = arena
	GameManager.current_arena_index = arena
	GameManager.arcade_mode_active = true
	reset_session_skills()
	run_score = 0
	run_diamonds = 0
	last_results = {}
	_summary_shown = false
	_begin_run()
	save_records()


## Arenas the player can pick: those with an arcade scene that were reached at least once.
func get_available_arenas() -> Array[int]:
	var out: Array[int] = []
	for arena in ARCADE_ARENAS:
		if is_arena_available(arena):
			out.append(arena)
	return out


func is_arena_available(arena: int) -> bool:
	if not ARCADE_ARENAS.has(arena):
		return false
	return arena == 0 or GameManager.has_visited_arena(arena)


## Path to the arena scene (falls back to arena 1). Used with SceneTransition.change_scene_to_file
## so only the chosen arena loads on demand without preloading every arena at boot.
func get_arena_scene_path(arena: int) -> String:
	return String(ARENA_SCENE_PATHS.get(arena, ARENA_SCENE_PATHS[0]))


## Loads the arena scene on demand (compatibility helper; prefer get_arena_scene_path).
func get_arena_scene(arena: int) -> PackedScene:
	return ResourceLoader.load(get_arena_scene_path(arena), "PackedScene") as PackedScene


## Background texture for the menu preview, loaded on demand so full arena backgrounds are
## not pinned in RAM outside the picker (null if the arena has none).
func get_arena_preview(arena: int) -> Texture2D:
	var path: String = String(ARENA_PREVIEW_PATHS.get(arena, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path, "Texture2D") as Texture2D


func get_best_score(arena: int) -> int:
	return int(_get_record(arena).get("best_score", 0))


func get_best_phase(arena: int) -> int:
	return int(_get_record(arena).get("best_phase", 0))


func _get_record(arena: int) -> Dictionary:
	return records.get(arena, {})


## Called by PhaseManager when a phase begins. The first phase after a death starts a new run.
func on_phase_started(phase: int) -> void:
	if not _run_active:
		_begin_run()
	current_phase = phase


## Called by PhaseManager when the phase goal is reached.
func on_phase_cleared(phase: int) -> void:
	if not _run_active:
		return
	_add_run_points(phase * phase_clear_bonus * multiplier)


## Called on death or when the phase timer runs out. Saves the records, keeps the
## results for the HUD and makes the next load start from the session checkpoint phase
## (Phase 1 before reaching the first skill menu, then Phase 5, 10, 15...).
func end_run() -> void:
	GameManager.phase_to_start = maxi(session_checkpoint_phase, 1)
	if not _run_active:
		return
	_run_active = false
	var best_score: int = get_best_score(arena_index)
	var new_best: bool = run_score > best_score
	best_score = maxi(best_score, run_score)
	records[arena_index] = {
		"best_score": best_score,
		"best_phase": maxi(get_best_phase(arena_index), current_phase),
	}
	last_results = {
		"arena": arena_index,
		"score": run_score,
		"phase": current_phase,
		"diamonds": run_diamonds,
		"best_score": best_score,
		"new_best": new_best,
	}
	_log_message(["Arcade run over:", last_results])
	save_records()
	CurrencyManager.save_wallet()
	_break_combo()
	run_ended.emit(last_results)


## Called when the main menu opens: closes a run that was left from the pause menu.
func leave_arcade() -> void:
	if GameManager.arcade_mode_active:
		end_run()
	reset_session_skills()
	run_score = 0
	run_diamonds = 0
	GameManager.phase_to_start = 1
	last_results = {}
	GameManager.arcade_mode_active = false


## Returns the results of the last run for the HUD summary. Only the first death of an
## arcade session gets one; after that it returns empty (nothing to show).
func take_last_results() -> Dictionary:
	var results: Dictionary = last_results
	last_results = {}
	if results.is_empty() or _summary_shown:
		return {}
	_summary_shown = true
	return results


func is_run_active() -> bool:
	return _run_active


## 0..1, how much of the combo window is left (for the HUD bar).
func get_combo_ratio() -> float:
	if chain == 0 or combo_window <= 0.0:
		return 0.0
	return clampf(combo_time_left / combo_window, 0.0, 1.0)


func _begin_run() -> void:
	# Keep run_score (TOTAL) and run_diamonds persistent across deaths/reloads within
	# the same Arcade session; only combo state resets on respawn.
	current_phase = 0
	chain = 0
	combo_time_left = 0.0
	multiplier = 1
	_run_active = true
	run_score_changed.emit(run_score)
	multiplier_changed.emit(multiplier)
	run_started.emit()


# --- Points, multiplier and diamonds -------------------------------------------------

func _on_points_added(points: int) -> void:
	if not GameManager.arcade_mode_active or not _run_active or not GameManager.can_add_score:
		return
	chain += 1
	combo_time_left = combo_window
	var new_multiplier: int = clampi(1 + floori(float(chain) / kills_per_step), 1, max_multiplier)
	if new_multiplier != multiplier:
		multiplier = new_multiplier
		multiplier_changed.emit(multiplier)
	_add_run_points(points * multiplier)


func _add_run_points(points: int) -> void:
	if points <= 0:
		return
	run_score += points
	run_score_changed.emit(run_score)
	var earned_total: int = floori(float(run_score) / points_per_diamond)
	if earned_total > run_diamonds:
		var gained: int = earned_total - run_diamonds
		run_diamonds = earned_total
		CurrencyManager.add_diamonds(gained)
		diamonds_earned.emit(gained, run_diamonds)


func _break_combo() -> void:
	chain = 0
	combo_time_left = 0.0
	if multiplier != 1:
		multiplier = 1
		multiplier_changed.emit(multiplier)


# --- Persistence ---------------------------------------------------------------------

func save_records() -> void:
	# Web builds only persist the pilot name (same rule as GameManager.save_data)
	if OS.has_feature("web"):
		return
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		_log_message(["Error saving arcade records", FileAccess.get_open_error()])
		return
	# JSON keys must be strings
	var arenas: Dictionary = {}
	for arena in records:
		arenas[str(arena)] = records[arena]
	file.store_string(JSON.stringify({"last_arena": arena_index, "arenas": arenas}))


func _load_records() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY:
		return
	arena_index = maxi(int(data.get("last_arena", 0)), 0)
	var arenas: Variant = data.get("arenas", {})
	if typeof(arenas) == TYPE_DICTIONARY:
		for key in arenas:
			var record: Variant = arenas[key]
			if typeof(record) == TYPE_DICTIONARY:
				_set_record(int(key), record.get("best_score", 0), record.get("best_phase", 0))
	# Old format (arena 1 only): best_score / best_phase at the top level
	if data.has("best_score"):
		_set_record(0, data.get("best_score", 0), data.get("best_phase", 0))


func _set_record(arena: int, score: Variant, phase: Variant) -> void:
	records[arena] = {
		"best_score": maxi(int(score), 0),
		"best_phase": maxi(int(phase), 0),
	}


## Clears arcade records and last selected arena.
func reset_records() -> void:
	records.clear()
	arena_index = 0
	run_score = 0
	run_diamonds = 0
	last_results = {}
	_summary_shown = false
	reset_session_skills()
	save_records()


# --- Roguelike session skills (Arcade only) ------------------------------------------

## Clears all roguelike skill upgrades, checkpoint and claimed menus for this arcade session.
func reset_session_skills() -> void:
	session_skills.clear()
	session_checkpoint_phase = 1
	session_menu_claimed_phases.clear()


## True if this checkpoint phase hasn't opened its skill menu yet during the current session.
func can_open_skill_menu_for_phase(phase: int) -> bool:
	if not GameManager.arcade_mode_active or phase <= 0:
		return false
	return not session_menu_claimed_phases.has(phase)


## Saves `phase` as the current Arcade respawn checkpoint and marks its skill menu as used
## so dying and respawning here does not allow re-opening the upgrade menu.
func claim_checkpoint_phase(phase: int) -> void:
	if not GameManager.arcade_mode_active or phase <= 0:
		return
	session_checkpoint_phase = maxi(session_checkpoint_phase, phase)
	session_menu_claimed_phases[phase] = true
	_log_message(["Arcade checkpoint claimed: Phase", session_checkpoint_phase])


## Number of 5-phase checkpoints reached in this Arcade session (0 for Ph 1-4, 1 at Ph 5+,
## 2 at Ph 10+, 3 at Ph 15+...). Always 0 outside Arcade mode.
func get_checkpoint_tier() -> int:
	if not GameManager.arcade_mode_active:
		return 0
	@warning_ignore("integer_division")
	return maxi(session_checkpoint_phase / CHECKPOINT_PHASE_STEP, 0)


## Enemy score multiplier from Arcade checkpoints: 1.0x (Ph 1-4), 1.25x (Ph 5+),
## 1.50x (Ph 10+), 1.75x (Ph 15+)... Always 1.0 outside Arcade mode.
func get_checkpoint_score_multiplier() -> float:
	if not GameManager.arcade_mode_active:
		return 1.0
	return 1.0 + float(get_checkpoint_tier()) * CHECKPOINT_SCORE_BONUS_PER_STEP


## Current upgrade level of a skill (always 0 outside arcade mode so Normal mode stays untouched).
func get_skill_level(skill_id: StringName) -> int:
	if not GameManager.arcade_mode_active:
		return 0
	return int(session_skills.get(skill_id, 0))


func get_skill_def(skill_id: StringName) -> Dictionary:
	for entry in ARCADE_SKILLS:
		if entry["id"] == skill_id:
			return entry
	return {}


func get_skill_max_level(skill_id: StringName) -> int:
	var def: Dictionary = get_skill_def(skill_id)
	return int(def.get("max_level", 0))


func is_skill_maxed(skill_id: StringName) -> bool:
	var max_lv: int = get_skill_max_level(skill_id)
	return max_lv <= 0 or get_skill_level(skill_id) >= max_lv


## Cost in diamonds for the next level of skill_id, or -1 if already maxed/invalid.
func get_skill_cost(skill_id: StringName) -> int:
	var def: Dictionary = get_skill_def(skill_id)
	if def.is_empty():
		return -1
	var level: int = get_skill_level(skill_id)
	var costs: Array = def.get("costs", [])
	if level < 0 or level >= costs.size():
		return -1
	return int(costs[level])


## Buys one level of skill_id using CurrencyManager diamonds. Returns true on success.
func buy_skill(skill_id: StringName) -> bool:
	if not GameManager.arcade_mode_active:
		return false
	if is_skill_maxed(skill_id):
		return false
	var cost: int = get_skill_cost(skill_id)
	if cost <= 0:
		return false
	if not CurrencyManager.spend_diamonds(cost):
		return false
	var new_level: int = get_skill_level(skill_id) + 1
	session_skills[skill_id] = new_level
	_log_message(["Arcade skill upgraded:", skill_id, "-> Lv.", new_level])
	skill_upgraded.emit(skill_id, new_level)
	return true


## Returns only the skills whose powerup spawner exists in the current arena scene.
func get_available_skills_for_scene(scene: Node) -> Array[Dictionary]:
	var available: Array[Dictionary] = []
	if scene == null:
		for entry in ARCADE_SKILLS:
			available.append(entry)
		return available

	var spawner_names: Dictionary = {}
	for node in scene.get_tree().get_nodes_in_group("powerup_spawners"):
		if is_instance_valid(node):
			spawner_names[node.name] = true

	for entry in ARCADE_SKILLS:
		var spawner_name: String = String(entry.get("spawner_name", ""))
		if spawner_names.has(spawner_name) or scene.get_node_or_null(spawner_name) != null:
			available.append(entry)

	if available.is_empty():
		for entry in ARCADE_SKILLS:
			available.append(entry)
	return available


## Picks up to `count` random skills available in `scene` for the roguelike draft menu.
## Prioritizes non-maxed skills so already-maxed upgrades don't crowd out active choices.
func pick_random_skills_for_scene(scene: Node, count: int = 3) -> Array[Dictionary]:
	var available: Array[Dictionary] = get_available_skills_for_scene(scene)
	var upgradable: Array[Dictionary] = []
	var maxed: Array[Dictionary] = []
	for entry in available:
		if is_skill_maxed(entry["id"]):
			maxed.append(entry)
		else:
			upgradable.append(entry)
	upgradable.shuffle()
	maxed.shuffle()
	var picked: Array[Dictionary] = []
	for entry in upgradable:
		if picked.size() >= count:
			break
		picked.append(entry)
	for entry in maxed:
		if picked.size() >= count:
			break
		picked.append(entry)
	return picked


## True if at least one powerup available in `scene` can still be upgraded.
func has_upgradable_skills_in_scene(scene: Node) -> bool:
	for entry in get_available_skills_for_scene(scene):
		if not is_skill_maxed(entry["id"]):
			return true
	return false


## Effective ShootTimer wait_time for Ally Saw (lower = faster shooting).
func get_ally_saw_fire_interval(base_wait_time: float = 0.5) -> float:
	var level: int = get_skill_level(&"ally_saw")
	if level <= 0:
		return base_wait_time
	return maxf(base_wait_time - float(level) * ALLY_SAW_RATE_STEP, ALLY_SAW_MIN_RATE)


## Bonus duration (seconds) added to Laser Shield.
func get_shield_bonus_duration() -> float:
	return float(get_skill_level(&"shield")) * SHIELD_DURATION_STEP


## Bonus duration (seconds) added to TimeWarp.
func get_timewarp_bonus_duration() -> float:
	return float(get_skill_level(&"timewarp")) * TIMEWARP_DURATION_STEP


## Total radial beams fired by Quad Laser (4 base -> 5 quintuple, 6 sextuple in Arcade).
func get_quad_laser_beam_count() -> int:
	return 4 + get_skill_level(&"quad_laser")


## Total lasers fired per shot while Triple Shot is active (3 base -> 4, 5, 6 in Arcade).
func get_triple_shot_count() -> int:
	return 3 + get_skill_level(&"triple_shot")


## Bonus scan radius (world pixels) added to Scanner.
func get_scanner_bonus_radius() -> float:
	return float(get_skill_level(&"scanner")) * SCANNER_RADIUS_STEP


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
