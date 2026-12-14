extends Node2D
## Shared root base for arena powerup spawners.
##
## Caps uncollected powerup pickups both per spawner (max_active_pickups) and globally across
## the entire arena (MAX_ARENA_PICKUPS) so long runs or hitbox-disabled sessions never flood
## the map with unlimited pickup instances.

const PICKUP_GROUP: StringName = &"powerup_pickups"
## Maximum total uncollected powerup pickups allowed across all spawners in one arena.
const MAX_ARENA_PICKUPS: int = 7

## Maximum uncollected pickups this individual spawner may keep on the field at once.
@export var max_active_pickups: int = 2

var _active_pickups: Array[Node] = []


## True when this spawner and the arena both have room for another uncollected pickup.
func can_spawn_pickup() -> bool:
	_prune_active_pickups()
	if max_active_pickups > 0 and _active_pickups.size() >= max_active_pickups:
		return false
	if get_tree().get_nodes_in_group(PICKUP_GROUP).size() >= MAX_ARENA_PICKUPS:
		return false
	return true


## Registers a newly spawned pickup against both this spawner's cap and the arena cap.
func register_pickup(pickup: Node) -> void:
	if not is_instance_valid(pickup):
		return
	pickup.add_to_group(PICKUP_GROUP)
	_active_pickups.append(pickup)


func _prune_active_pickups() -> void:
	for i in range(_active_pickups.size() - 1, -1, -1):
		var pickup: Node = _active_pickups[i]
		if not is_instance_valid(pickup) or pickup.is_queued_for_deletion() \
				or not pickup.is_in_group(PICKUP_GROUP):
			_active_pickups.remove_at(i)
