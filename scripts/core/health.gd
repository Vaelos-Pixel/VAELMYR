class_name Health
extends Node
## Points de vie réutilisables (joueur, monstres...).

signal changed(current: float, maximum: float)
signal died

@export var max_health := 100.0

var current := 0.0


func _ready() -> void:
	current = max_health


func damage(amount: float) -> void:
	if is_dead():
		return
	current = maxf(0.0, current - amount)
	changed.emit(current, max_health)
	if current <= 0.0:
		died.emit()


func heal(amount: float) -> void:
	if is_dead():
		return
	current = minf(max_health, current + amount)
	changed.emit(current, max_health)


func set_max(value: float) -> void:
	max_health = value
	current = minf(current, max_health)
	changed.emit(current, max_health)


func reset() -> void:
	current = max_health
	changed.emit(current, max_health)


func is_dead() -> bool:
	return current <= 0.0


func ratio() -> float:
	return current / max_health if max_health > 0.0 else 0.0
