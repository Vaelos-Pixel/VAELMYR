#!/bin/sh
# Après un premier import Godot : garde les textures intégrées aux .glb (Godot en extrait
# sinon une copie par modèle) et désactive les LOD, inutiles en low-poly.
cd "$(dirname "$0")/../.." || exit 1
for imp in assets/models/dungeons/*/*.glb.import assets/models/*.glb.import assets/models/characters/*.glb.import assets/models/npcs/*.glb.import assets/models/mobs/*.glb.import assets/models/island/*.glb.import; do
	[ -f "$imp" ] || continue
	sed -i 's/gltf\/embedded_image_handling=1/gltf\/embedded_image_handling=3/; s/meshes\/generate_lods=true/meshes\/generate_lods=false/' "$imp"
done
# Copies de textures extraites par Godot lors du premier import.
rm -f assets/models/dungeons/*/*.png assets/models/dungeons/*/*.png.import assets/models/*.png assets/models/*.png.import assets/models/characters/*.png assets/models/characters/*.png.import assets/models/npcs/*.png assets/models/npcs/*.png.import assets/models/mobs/*.png assets/models/mobs/*.png.import assets/models/island/*.png assets/models/island/*.png.import
