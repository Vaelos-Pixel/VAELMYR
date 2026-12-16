class_name Auction
extends RefCounted
## Hôtel des ventes de Vaelmyr (tenu par Octave, sur la place du portail).
##
## Le jeu est solo : les autres « vendeurs » sont des marchands de Vaelmyr simulés. Leurs annonces sont
## renouvelées toutes les heures (même tirage pour la même heure), et des acheteurs passent régulièrement
## acheter tes annonces si le prix est raisonnable par rapport au prix du marché.
##
## L'état est rangé dans player.auction (sauvegardé) :
##   mine     : tes annonces  [{id, amount, price (à l'unité), posted, ends, sell_at}]
##   bought   : annonces du marché déjà achetées cette heure  {clé: true}
##   earnings : argent des ventes à récupérer
##   history  : les 30 dernières opérations  [{kind: "buy"/"sell"/"expire", id, amount, total, at}]
##   hour     : l'heure des annonces en cours

const DURATIONS := [[2, "2 h"], [8, "8 h"], [24, "24 h"]] ## heures
const DEPOSIT := 0.02 ## frais de dépôt (perdus si l'annonce est retirée ou expire)
const TAX := 0.05 ## taxe sur la vente
const TAX_VIP := 0.03 ## taxe réduite pour un VIP 5 et plus
const MAX_LISTINGS := 12 ## nombre d'annonces simultanées
const MARKET_SIZE := 42 ## annonces des marchands par heure

const CATEGORIES := [["all", "Tout"], ["class_weapon", "Armes de classe"], ["gear", "Équipement"],
	["tool", "Outils"], ["resource", "Ressources"], ["material", "Matériaux"], ["consumable", "Consommables"],
	["trophy", "Trophées"], ["mount", "Montures"]]
const SORTS := [["price_up", "Prix croissant"], ["price_down", "Prix décroissant"], ["tier", "Tier"], ["name", "Nom"]]

const SELLERS := ["Aldric", "Brunehilde", "Cassian", "Dagny", "Eirik", "Freya", "Gunnar", "Ingrid", "Joran", "Liv",
	"Magnus", "Nessa", "Olrik", "Ragna", "Sigrid", "Torvald", "Ulla", "Vidar", "Ylfa", "Hakon"]

## Valeur de base d'un objet de tier 1, par type.
const BASE_VALUE := {"Ressource": 6, "Matériau": 16, "Trophée": 30, "Potion": 22, "Nourriture": 18, "Outil": 70,
	"Arme": 140, "Armure": 120, "Bouclier": 110, "Arme de héros": 260, "Arme de classe": 320, "Monture": 3500,
	"Poussière": 45}


static func now() -> int:
	return int(Time.get_unix_time_from_system())


static func category_of(id: String) -> String:
	var item: Dictionary = GameData.ITEMS.get(id, {})
	var type: String = item.get("type", "")
	match type:
		"Arme de classe", "Arme de héros":
			return "class_weapon"
		"Arme", "Armure", "Bouclier":
			return "gear"
		"Outil":
			return "tool"
		"Ressource":
			return "resource"
		"Matériau":
			return "material"
		"Potion", "Nourriture":
			return "consumable"
		"Trophée", "Poussière":
			return "trophy"
		"Monture":
			return "mount"
	if item.has("slot"):
		return "gear"
	return "trophy"


## Ce qu'on peut mettre en vente : tout sauf les objets de quête, les gemmes serties et ce qui n'a pas de valeur.
static func tradeable(id: String) -> bool:
	var item: Dictionary = GameData.ITEMS.get(id, {})
	if item.is_empty() or item.get("quest", false) or item.get("bound", false):
		return false
	return true


## Prix du marché à l'unité (argent). Il double à peu près à chaque tier.
static func market_price(id: String) -> int:
	var item: Dictionary = GameData.ITEMS.get(id, {})
	var tier := int(item.get("tier", 1))
	var base := float(BASE_VALUE.get(item.get("type", ""), 50))
	return maxi(1, roundi(base * pow(2.15, tier - 1)))


## Les annonces des marchands pour l'heure en cours (toujours les mêmes pour une heure donnée).
static func market(player: Node) -> Array:
	var hour := now() / 3600
	var state := state_of(player)
	if int(state.get("hour", -1)) != hour:
		state["hour"] = hour
		state["bought"] = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("vaelmyr_auction_%d" % hour)
	var pool: Array = []
	for id in GameData.ITEMS:
		if tradeable(id) and not String(id).begins_with("mount_"):
			pool.append(id)
	pool.sort()
	var out: Array = []
	var bought: Dictionary = state["bought"]
	for i in MARKET_SIZE:
		var id: String = pool[rng.randi_range(0, pool.size() - 1)]
		var item: Dictionary = GameData.ITEMS[id]
		var stack := 1
		if not item.has("slot") and item.get("type", "") != "Outil":
			stack = [1, 5, 10, 20, 50][rng.randi_range(0, 4)]
		var unit := maxi(1, roundi(market_price(id) * rng.randf_range(0.82, 1.32)))
		var key := "%d_%d" % [hour, i]
		if bought.has(key):
			continue
		out.append({"key": key, "id": id, "amount": stack, "price": unit, "seller": SELLERS[rng.randi_range(0, SELLERS.size() - 1)],
			"ends": (hour + 1) * 3600 + rng.randi_range(0, 20) * 3600})
	# Une monture rare de temps en temps
	if rng.randf() < 0.5:
		var key := "%d_mount" % hour
		if not bought.has(key):
			var mid: String = ["mount_cheval", "mount_loup"][rng.randi_range(0, 1)]
			out.append({"key": key, "id": mid, "amount": 1, "price": roundi(market_price(mid) * rng.randf_range(1.0, 1.4)),
				"seller": SELLERS[rng.randi_range(0, SELLERS.size() - 1)], "ends": (hour + 6) * 3600})
	return out


static func state_of(player: Node) -> Dictionary:
	var s: Dictionary = player.auction
	for k in ["mine", "history"]:
		if not s.has(k):
			s[k] = []
	if not s.has("bought"):
		s["bought"] = {}
	if not s.has("earnings"):
		s["earnings"] = 0
	return s


static func tax_rate(player: Node) -> float:
	return TAX_VIP if player.is_premium() and player.vip_level() >= 5 else TAX


## Filtre et trie une liste d'annonces.
static func filter(listings: Array, query: String, category: String, tier: int, sort: String) -> Array:
	var q := query.strip_edges().to_lower()
	var out: Array = []
	for l in listings:
		var id: String = l["id"]
		if category != "all" and category_of(id) != category:
			continue
		if tier > 0 and GameData.item_tier(id) != tier:
			continue
		if q != "" and not GameData.item_name(id).to_lower().contains(q):
			continue
		out.append(l)
	match sort:
		"price_up":
			out.sort_custom(func(a, b): return int(a["price"]) < int(b["price"]))
		"price_down":
			out.sort_custom(func(a, b): return int(a["price"]) > int(b["price"]))
		"tier":
			out.sort_custom(func(a, b): return GameData.item_tier(a["id"]) > GameData.item_tier(b["id"]))
		"name":
			out.sort_custom(func(a, b): return GameData.item_name(a["id"]) < GameData.item_name(b["id"]))
	return out


## Achète une annonce du marché (le lot entier).
static func buy(player: Node, listing: Dictionary) -> bool:
	var total := int(listing["price"]) * int(listing["amount"])
	if not player.spend_silver(total):
		return false
	var state := state_of(player)
	(state["bought"] as Dictionary)[listing["key"]] = true
	player.inventory.add(listing["id"], int(listing["amount"]))
	_log(player, "buy", listing["id"], int(listing["amount"]), total)
	player.message.emit("Hôtel des ventes : tu as acheté %d × %s à %s pour %d pièces d'argent." % [
		int(listing["amount"]), GameData.item_name(listing["id"]), listing["seller"], total])
	player.auction_changed.emit()
	return true


static func deposit_fee(id: String, amount: int, unit: int, hours: int) -> int:
	return maxi(1, roundi(unit * amount * DEPOSIT * (1.0 + hours / 24.0)))


## Met un lot du sac en vente. Le dépôt est payé tout de suite.
static func post(player: Node, id: String, amount: int, unit: int, hours: int) -> bool:
	var state := state_of(player)
	var mine: Array = state["mine"]
	if mine.size() >= MAX_LISTINGS:
		player.message.emit("Tu as déjà %d annonces en cours : attends qu'elles se vendent ou retires-en une." % MAX_LISTINGS)
		return false
	if amount <= 0 or player.inventory.count(id) < amount:
		player.message.emit("Tu n'as pas assez de %s dans ton sac." % GameData.item_name(id))
		return false
	if unit <= 0:
		return false
	var fee := deposit_fee(id, amount, unit, hours)
	if not player.spend_silver(fee):
		return false
	player.inventory.remove(id, amount)
	var t := now()
	mine.append({"id": id, "amount": amount, "price": unit, "posted": t, "ends": t + hours * 3600,
		"sell_at": t + sale_delay(id, unit), "fee": fee})
	player.message.emit("Hôtel des ventes : %d × %s mis en vente à %d pièces l'unité (dépôt %d)." % [amount, GameData.item_name(id), unit, fee])
	player.auction_changed.emit()
	return true


## Combien de temps avant qu'un acheteur passe : vite si le prix est bas, jamais s'il est bien trop cher.
static func sale_delay(id: String, unit: int) -> int:
	var ratio := float(unit) / float(market_price(id))
	if ratio > 1.7:
		return 1 << 30
	var r := clampf((ratio - 0.5) / 1.2, 0.0, 1.0)
	return roundi(randf_range(25.0, 60.0) + r * r * randf_range(300.0, 1500.0))


## Un acheteur trouvé ? Une annonce expirée ? À appeler de temps en temps (le HUD le fait toutes les 5 s).
static func tick(player: Node) -> void:
	var state := state_of(player)
	var mine: Array = state["mine"]
	var t := now()
	var changed := false
	for l in mine.duplicate():
		if t >= int(l["sell_at"]) and int(l["sell_at"]) < int(l["ends"]):
			var total := int(l["price"]) * int(l["amount"])
			var net := total - roundi(total * tax_rate(player))
			state["earnings"] = int(state["earnings"]) + net
			mine.erase(l)
			_log(player, "sell", l["id"], int(l["amount"]), net)
			player.message.emit("Hôtel des ventes : %s a acheté ton lot de %d × %s ! %d pièces t'attendent chez Octave." % [
				SELLERS[randi() % SELLERS.size()], int(l["amount"]), GameData.item_name(l["id"]), net])
			Sfx.play("coin")
			changed = true
		elif t >= int(l["ends"]):
			mine.erase(l)
			player.inventory.add(l["id"], int(l["amount"]))
			_log(player, "expire", l["id"], int(l["amount"]), 0)
			player.message.emit("Hôtel des ventes : ton annonce %s a expiré, le lot revient dans ton sac." % GameData.item_name(l["id"]))
			changed = true
	if changed:
		player.auction_changed.emit()


## Retire une annonce : le lot revient dans le sac, le dépôt est perdu.
static func cancel(player: Node, listing: Dictionary) -> void:
	var mine: Array = state_of(player)["mine"]
	if not mine.has(listing):
		return
	mine.erase(listing)
	player.inventory.add(listing["id"], int(listing["amount"]))
	player.message.emit("Annonce retirée : %d × %s revient dans ton sac." % [int(listing["amount"]), GameData.item_name(listing["id"])])
	player.auction_changed.emit()


static func collect(player: Node) -> int:
	var state := state_of(player)
	var amount := int(state["earnings"])
	if amount <= 0:
		return 0
	state["earnings"] = 0
	player.add_silver(amount)
	player.auction_changed.emit()
	return amount


## Prix le plus bas affiché pour un objet (pour aider à fixer son prix).
static func lowest_price(player: Node, id: String) -> int:
	var best := -1
	for l in market(player):
		if l["id"] == id and (best < 0 or int(l["price"]) < best):
			best = int(l["price"])
	return best


static func _log(player: Node, kind: String, id: String, amount: int, total: int) -> void:
	var history: Array = state_of(player)["history"]
	history.push_front({"kind": kind, "id": id, "amount": amount, "total": total, "at": now()})
	while history.size() > 30:
		history.pop_back()
