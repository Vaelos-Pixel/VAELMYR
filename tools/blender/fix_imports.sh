#!/bin/sh
# Après un premier import Godot : garde la palette intégrée aux .glb (pas de copie
# extraite par modèle) et désactive les LOD, inutiles en low-poly.
cd "$(dirname "$0")/../.." || exit 1
for imp in assets/models/*.glb.import; do
	sed -i 's/gltf\/embedded_image_handling=1/gltf\/embedded_image_handling=3/; s/meshes\/generate_lods=true/meshes\/generate_lods=false/' "$imp"
	base="${imp%.glb.import}"
	rm -f "${base}_palette.png" "${base}_palette.png.import"
done
