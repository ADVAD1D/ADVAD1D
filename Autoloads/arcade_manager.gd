extends Node
## Steam Demo stub for ArcadeManager.
## Arcade mode is stripped from the demo build; this minimal autoload keeps existing
## references compiling cleanly while guaranteeing arcade mode can never be started.

signal run_score_changed(run_score: int)
signal multiplier_changed(multiplier: int)
signal diamonds_earned(amount: int, run_diamonds: int)
signal run_started
signal run_ended(results: Dictionary)
signal skill_upgraded(skill_id: StringName, new_level: int)

const PREVIEW_REGION: Rect2i = Rect2i(0, 0, 400, 280)
const ALLY_SAW_RATE_STEP: float = 0.08
const ALLY_SAW_MIN_RATE: float = 0.14
const SHIELD_DURATION_STEP: float = 2.0
const TIMEWARP_DURATION_STEP: float = 1.0
const SCANNER_RADIUS_STEP: float = 100.0
const CHECKPOINT_PHASE_STEP: int = 5
const CHECKPOINT_SCORE_BONUS_PER_STEP: float = 0.25
const ARCADE_SKILLS: Array[Dictionary] = []

var arena_index: int = 0
var run_score: int = 0
var multiplier: int = 1
var current_phase: int = 0
var run_diamonds: int = 0
var records: Dictionary = {}
var last_results: Dictionary = {}
var session_skills: Dictionary = {}
var session_checkpoint_phase: int = 1


func start_run(_arena: int = 0) -> void:
	GameManager.arcade_mode_active = false


func get_available_arenas() -> Array[int]:
	return []


func is_arena_available(_arena: int) -> bool:
	return false


func get_arena_scene_path(_arena: int) -> String:
	return "res://Scenes/main.tscn"


func get_arena_preview(_arena: int) -> Texture2D:
	return null


func get_best_score(_arena: int) -> int:
	return 0


func get_best_phase(_arena: int) -> int:
	return 0


func on_phase_started(_phase: int) -> void:
	pass


func on_phase_cleared(_phase: int) -> void:
	pass


func end_run() -> void:
	GameManager.arcade_mode_active = false


func leave_arcade() -> void:
	GameManager.arcade_mode_active = false


func take_last_results() -> Dictionary:
	return {}


func is_run_active() -> bool:
	return false


func get_combo_ratio() -> float:
	return 0.0


func reset_records() -> void:
	pass


func reset_session_skills() -> void:
	pass


func can_open_skill_menu_for_phase(_phase: int) -> bool:
	return false


func claim_checkpoint_phase(_phase: int) -> void:
	pass


func get_checkpoint_tier() -> int:
	return 0


func get_checkpoint_score_multiplier() -> float:
	return 1.0


func get_skill_level(_skill_id: StringName) -> int:
	return 0


func is_skill_maxed(_skill_id: StringName) -> bool:
	return true


func get_skill_cost(_skill_id: StringName) -> int:
	return -1


func buy_skill(_skill_id: StringName) -> bool:
	return false


func get_available_skills_for_scene(_scene: Node) -> Array[Dictionary]:
	return []


func pick_random_skills_for_scene(_scene: Node, _count: int = 3) -> Array[Dictionary]:
	return []


func has_upgradable_skills_in_scene(_scene: Node) -> bool:
	return false


func get_ally_saw_fire_interval(base_wait_time: float = 0.5) -> float:
	return base_wait_time


func get_shield_bonus_duration() -> float:
	return 0.0


func get_timewarp_bonus_duration() -> float:
	return 0.0


func get_quad_laser_beam_count() -> int:
	return 4


func get_triple_shot_count() -> int:
	return 3


func get_scanner_bonus_radius() -> float:
	return 0.0
