extends Node
## Steam Demo CurrencyManager (diamonds are earned in Arcade mode in the full version).

signal diamonds_changed(total: int)

var diamonds: int = 0
var lifetime_diamonds: int = 0


func add_diamonds(_amount: int) -> void:
	pass


func can_afford(_cost: int) -> bool:
	return false


func spend_diamonds(_cost: int) -> bool:
	return false


func save_wallet() -> void:
	pass


func reset_wallet() -> void:
	diamonds = 0
	lifetime_diamonds = 0
	diamonds_changed.emit(0)
