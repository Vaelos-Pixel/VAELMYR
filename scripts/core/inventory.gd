class_name Inventory
extends Node
## Inventaire simple : identifiant d'objet -> quantité.

signal changed

var items: Dictionary = {}


func add(id: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	items[id] = count(id) + amount
	changed.emit()


func remove(id: String, amount: int = 1) -> bool:
	if count(id) < amount:
		return false
	items[id] -= amount
	if items[id] <= 0:
		items.erase(id)
	changed.emit()
	return true


func count(id: String) -> int:
	return items.get(id, 0)


func has_all(requirements: Dictionary) -> bool:
	for id in requirements:
		if count(id) < requirements[id]:
			return false
	return true
