class_name IslandPlot
extends Workbench
## Parcelle de l'île : point cliquable (panneau ou porte) qui ouvre la fenêtre de la parcelle.
## station_kind vaut "plot_<n>" : le HUD reconnaît ce préfixe.

var index := 0
var building := ""
var locked := false


static func make(plot_index: int, kind: String, is_locked: bool) -> IslandPlot:
	var spot := IslandPlot.new()
	spot.index = plot_index
	spot.building = kind
	spot.locked = is_locked
	spot.station_kind = "plot_%d" % plot_index
	spot.name = "PlotSpot_%d" % plot_index
	spot.interact_range = 3.2
	spot.collision_layer = 8
	spot.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.7
	cylinder.height = 1.6
	shape.shape = cylinder
	shape.position = Vector3(0, 0.8, 0)
	spot.add_child(shape)
	# Point d'accès : la porte de la maison, l'entrée de la clôture, ou le panneau
	spot.position = Vector3(0, 0, 1.0) if kind == "house" else Vector3(0, 0, Island.PLOT * 0.5 - (0.3 if kind == "farm" else 0.6))
	return spot


func _ready() -> void:
	add_to_group("island_plots")
	var names := {"house": "Maison", "farm": "Ferme"}
	display_name = "Parcelle %d" % (index + 1) if building == "" else "%s · parcelle %d" % [names.get(building, ""), index + 1]
	if locked:
		display_name = "Parcelle %d (verrouillée)" % (index + 1)
