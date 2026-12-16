class_name SaveData
extends RefCounted
## Sauvegarde locale des personnages (2 emplacements), dans user://.
## Chaque personnage : nom, héros, inventaire et équipement.

## Fichier de sauvegarde (les tests peuvent le rediriger).
static var path := "user://vaelmyr_personnages.json"
const MAX_SLOTS := 2
const NAME_MIN := 3
const NAME_MAX := 16


static func load_slots() -> Array:
	var slots: Array = []
	slots.resize(MAX_SLOTS)
	if not FileAccess.file_exists(path):
		return slots
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary and parsed.get("slots") is Array:
		for i in mini(MAX_SLOTS, parsed["slots"].size()):
			if parsed["slots"][i] is Dictionary:
				slots[i] = parsed["slots"][i]
	return slots


static func save_slots(slots: Array) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"version": 1, "slots": slots}, "\t"))


static func get_slot(index: int) -> Dictionary:
	var slots := load_slots()
	return slots[index] if index >= 0 and index < slots.size() and slots[index] is Dictionary else {}


static func write_slot(index: int, data: Dictionary) -> void:
	var slots := load_slots()
	slots[index] = data
	save_slots(slots)


static func delete_slot(index: int) -> void:
	var slots := load_slots()
	slots[index] = null
	save_slots(slots)


## Renvoie un message d'erreur, ou "" si le nom est valide.
static func validate_name(name: String, ignore_slot := -1) -> String:
	var clean := name.strip_edges()
	if clean.length() < NAME_MIN or clean.length() > NAME_MAX:
		return "Le nom doit faire entre %d et %d caractères." % [NAME_MIN, NAME_MAX]
	var regex := RegEx.create_from_string("^[\\p{L}0-9 _'-]+$")
	if regex.search(clean) == null:
		return "Lettres, chiffres, espaces, - et _ seulement."
	var slots := load_slots()
	for i in slots.size():
		if i != ignore_slot and slots[i] is Dictionary and str(slots[i]["name"]).to_lower() == clean.to_lower():
			return "Ce nom est déjà pris."
	return ""
