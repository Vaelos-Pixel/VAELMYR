# Vaelmyr

Prototype de MMORPG en 3D low-poly, fait avec **Godot 4.6**.
Inspiré des MMO « bac à sable » (récolte, artisanat, économie entre joueurs,
c'est l'équipement qui définit le rôle), avec un monde et un contenu originaux.

## Ce que le prototype contient déjà

- Une petite carte 3D avec un camp, des arbres, des rochers et des loups.
- **Déplacement au clic** (clic gauche sur le sol, ou garder le clic enfoncé pour suivre la souris).
- **Récolte** : clic sur un arbre (bois) ou un rocher (pierre). Les ressources s'épuisent puis repoussent.
- **Artisanat** à l'établi : Planche, Épée de pierre, Armure de cuir.
- **Équipement qui donne les compétences** : l'épée débloque *Frappe lourde*, l'armure débloque *Second souffle*.
- **Combat** contre des loups qui se promènent, attaquent quand on s'approche, laissent de la peau et réapparaissent.
- Mort et retour au point de départ.

## Ouvrir le jeu dans Godot (pas à pas)

1. Installe **Godot 4.6** (version « Standard », pas besoin de la version .NET) : https://godotengine.org/download
2. Télécharge ce projet : sur GitHub, bouton vert **Code** → **Download ZIP**, puis décompresse le dossier.
   (Ou avec Git : `git clone https://github.com/vaelos-pixel/vaelmyr.git`)
3. Lance Godot. Dans la fenêtre « Gestionnaire de projets », clique sur **Importer**,
   choisis le fichier `project.godot` dans le dossier décompressé, puis **Importer et modifier**.
4. La première ouverture prend quelques secondes (Godot prépare les fichiers).
5. Appuie sur **F5** (ou le bouton ▶ en haut à droite) pour jouer.

## Commandes

| Action | Touche |
|---|---|
| Se déplacer / récolter / attaquer / utiliser l'établi | Clic gauche |
| Compétence de l'arme (Frappe lourde) | Q (A sur un clavier AZERTY) |
| Compétence de l'armure (Second souffle) | W (Z sur un clavier AZERTY) |
| Inventaire | I |
| Artisanat | C |
| Zoom | Molette |

Petit parcours pour tester : coupe 6 bois, casse 3 pierres, va à l'établi, fabrique 3 planches
puis l'épée, équipe-la (I → Équiper), et va chasser les loups plus loin du camp.

## Organisation du projet

```
scenes/          Les scènes Godot (carte, joueur, loup, arbre, rocher, établi)
scripts/core/    Données du jeu (objets, recettes), inventaire, points de vie
scripts/characters/  Joueur, contrôles (souris/clavier), monstres
scripts/world/   Ressources, établi, barres de vie, textes flottants
scripts/ui/      Interface (vie, compétences, inventaire, artisanat, messages)
tests/           Test automatique d'une partie
```

- **Ajouter un objet ou une recette** : tout est dans `scripts/core/game_data.gd`.
- **Changer un modèle** : les formes simples (cubes, cylindres) sont des placeholders.
  Tu pourras les remplacer par tes modèles Blender (export `.glb`) dans les scènes de `scenes/`.

## Prévu pour le multijoueur

Le personnage ne lit jamais directement la souris ou le clavier : le `PlayerController`
transforme les clics en **commandes** (`move_to`, `interact`, `use_ability`, `craft`, `equip`)
et le `Player` les exécute en vérifiant qu'elles sont valides (distance à l'établi,
ressources suffisantes...). En multijoueur, ces mêmes commandes seront envoyées au serveur,
qui fera ces vérifications à la place du client. Les données (objets, recettes) sont
au même endroit pour pouvoir être partagées entre le serveur et le jeu.

## Test automatique

```
godot --headless --fixed-fps 60 --script res://tests/smoke_test.gd
```

Il joue une partie courte (récolte, artisanat, équipement, combat) et affiche `RÉSULTAT : OK`.
