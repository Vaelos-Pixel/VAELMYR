class_name PlayerSkills
extends RefCounted
## Lance les compétences des classes (données dans ClassData.SKILLS).
## cast() renvoie "" si la compétence part, sinon la raison (pas de cible, trop loin...) :
## dans ce cas ni le mana ni la recharge ne sont consommés.


static func cast(p: Player, s: Dictionary, aim: Vector3, picked: Mob) -> String:
	var range_bonus := p.range_bonus() if s.get("projectile", "") != "" else 0.0
	match s["kind"]:
		"strike":
			var mob := p.melee_target(picked, s.get("range", 2.5))
			if mob == null:
				# Sans ennemi au contact : le coup part quand même devant soi
				p.face_now(aim)
				p.play_attack("attack2")
				p.swing_free(aim, s.get("range", 2.5) + 0.5, s["color"], true)
				for other in p.mobs_in_front(aim, s.get("range", 2.5) + 0.8):
					p.hit_with(other, s, s["power"])
				p.push_forward(1.6)
				p.add_after_buff(s)
				return ""
			p.face_now(mob.global_position)
			p.play_attack("attack2")
			p.hit_with(mob, s, s["power"])
			if s.has("cleave"):
				var second := _nearest_other(p, mob, mob.global_position, s["cleave"][0])
				if second:
					p.apply_hit(second, p.get_damage() * s["cleave"][1], {}, p.global_position)
			p.push_forward(1.6)
		"shot":
			var mob := p.ranged_target(picked, s.get("range", 14.0) + range_bonus, aim)
			if mob == null:
				if s.has("self_heal_if_no_target"):
					p.heal_self(p.heal_amount(s["self_heal_if_no_target"]), s["color"])
					return ""
				# Sans cible : le projectile part tout droit vers le point visé
				var dest := _clamp_point(p, aim, s.get("range", 14.0) + range_bonus)
				if dest.distance_to(p.global_position) < 2.0:
					dest = p.global_position - p.model.global_basis.z * (s.get("range", 14.0) + range_bonus)
				p.face_now(dest)
				var fire_free := func():
					if not is_instance_valid(p) or p.is_dead():
						return
					p.play_attack("attack1")
					var hand := p.cast_origin()
					if s["projectile"] != "arrow":
						SpellFx.muzzle(p.get_parent(), hand, s["projectile"])
					Projectile.launch_free(p.get_parent(), hand, dest, p, p.get_damage() * s["power"], s["projectile"], p.skill_effects(s, s["power"]))
				if s.get("cast", 0.0) > 0.0:
					p.ring_effect(p.global_position, 1.0, s["color"], s["cast"])
					p.hold(s["cast"])
					p.get_tree().create_timer(s["cast"]).timeout.connect(fire_free)
				else:
					fire_free.call()
				p.add_after_buff(s)
				return ""
			p.face_now(mob.global_position)
			var fire := func():
				if not is_instance_valid(p) or p.is_dead() or not is_instance_valid(mob) or mob.is_dead():
					return
				p.play_attack("attack1")
				var hand := p.cast_origin()
				if s["projectile"] != "arrow":
					SpellFx.muzzle(p.get_parent(), hand, s["projectile"])
				Projectile.launch(p.get_parent(), hand, mob, p, p.get_damage() * s["power"], s["projectile"], p.skill_effects(s, s["power"]))
			if s.get("cast", 0.0) > 0.0:
				p.ring_effect(p.global_position, 1.0, s["color"], s["cast"])
				p.hold(s["cast"])
				p.get_tree().create_timer(s["cast"]).timeout.connect(fire)
			else:
				fire.call()
		"nova":
			p.play_attack("attack2")
			p.ring_effect(p.global_position, s["radius"], s["color"])
			SpellFx.nova(p.get_parent(), p.global_position, s["color"], s["radius"])
			for mob in p.mobs_in_radius(p.global_position, s["radius"]):
				p.hit_with(mob, s, s["power"])
			p.shake(0.25)
		"zone":
			var point := _clamp_point(p, aim, s["range"])
			p.face_now(point)
			p.play_attack("attack2")
			p.ring_effect(point, s["radius"], s["color"], s["delay"] + 0.2)
			if int(s["ticks"]) == 1:
				SpellFx.meteor(p.get_parent(), point, s["color"], s["radius"], s["delay"])
			p.hold(minf(0.4, s["delay"]))
			for i in int(s["ticks"]):
				var when: float = s["delay"] + i * s["tick_time"]
				p.get_tree().create_timer(when).timeout.connect(func():
					if not is_instance_valid(p):
						return
					p.zone_strike(point, s, i == 0))
		"charge":
			var destination := _clamp_point(p, aim, s["range"])
			var mob := p.ranged_target(picked, s["range"], aim)
			if mob:
				var from := mob.global_position - p.global_position
				from.y = 0.0
				destination = mob.global_position - from.normalized() * 1.4
			p.dash_to(destination, s)
		"blink":
			var point := _clamp_point(p, aim, s["range"])
			p.ring_effect(p.global_position, 1.2, s["color"], 0.4)
			p.teleport(point)
			p.ring_effect(point, 1.2, s["color"], 0.4)
			p.add_after_buff(s)
		"backstep":
			for mob in p.mobs_in_radius(p.global_position, s["radius"]):
				p.hit_with(mob, s, 0.0)
			var away := p.global_position - aim
			away.y = 0.0
			if away.length() < 0.2:
				away = p.model.global_basis.z
			p.dash_to(p.global_position + away.normalized() * s["range"], s, true)
		"shadowstrike":
			var mob := p.ranged_target(picked, s["range"], aim)
			if mob == null:
				return "Aucune cible à portée."
			var forward := -mob.model.global_basis.z
			forward.y = 0.0
			p.ring_effect(p.global_position, 1.0, s["color"], 0.35)
			p.teleport(mob.global_position - forward.normalized() * 1.3)
			p.face_now(mob.global_position)
			p.play_attack("attack2")
			p.hit_with(mob, s, s["power"])
		"buff":
			p.add_buff(s["buff"], s["duration"], s["color"])
			if s["buff"].get("camouflage", false):
				p.set_camouflage(s["duration"])
			if s.has("radius"):
				p.ring_effect(p.global_position, s["radius"], s["color"])
				for mob in p.mobs_in_radius(p.global_position, s["radius"]):
					p.hit_with(mob, s, 0.0)
			if s.has("taunt_radius"):
				for mob in p.mobs_in_radius(p.global_position, s["taunt_radius"]):
					mob.taunt(p, 2.0)
		"shield":
			p.add_shield(s["amount"], s["duration"], s["color"])
			if s.has("buff"):
				p.add_buff(s["buff"], s["duration"], s["color"])
		"heal":
			p.heal_self(p.heal_amount(s["power"]), s["color"])
			if s.has("radius"):
				p.ring_effect(p.global_position, s["radius"], s["color"])
		"cleanse":
			p.heal_self(p.heal_amount(s["power"]), s["color"])
			p.cleanse()
		"sanctuary":
			var point := _clamp_point(p, aim, s["range"])
			p.start_sanctuary(point, s)
		"mark":
			var mob := p.ranged_target(picked, s["range"], aim)
			if mob == null:
				return "Aucune cible à portée."
			mob.apply_status("mark", s["duration"], s["amount"], p)
			p.marked = mob
			FloatingText.spawn(mob, "Marqué !", s["color"], 1.0)
			p.ring_effect(mob.global_position, 1.0, s["color"], 0.5)
		"taunt":
			var mob := p.ranged_target(picked, s["range"], aim)
			if mob == null:
				return "Aucune cible à portée."
			p.ring_effect(mob.global_position, s["radius"], s["color"])
			for other in p.mobs_in_radius(mob.global_position, s["radius"]):
				other.taunt(p, s["duration"])
				FloatingText.spawn(other, "Provoqué !", s["color"], 0.8)
		"converge":
			p.ring_effect(p.global_position, s["radius"], s["color"], 0.5)
			var caught := p.mobs_in_radius(p.global_position, s["radius"])
			for mob in caught:
				mob.pull_to(p.global_position)
				mob.taunt(p, 1.0)
			p.get_tree().create_timer(0.3).timeout.connect(func():
				for mob in caught:
					if is_instance_valid(mob) and not mob.is_dead():
						p.hit_with(mob, s, 0.0))
			p.shake(0.3)
	if s["kind"] in ["shot", "strike", "nova", "charge", "mark", "taunt"]:
		p.add_after_buff(s)
	return ""


static func _clamp_point(p: Player, aim: Vector3, max_range: float) -> Vector3:
	var offset := aim - p.global_position
	offset.y = 0.0
	if offset.length() > max_range:
		offset = offset.normalized() * max_range
	return p.global_position + offset


static func _nearest_other(p: Player, exclude: Mob, center: Vector3, radius: float) -> Mob:
	var best: Mob = null
	for mob in p.mobs_in_radius(center, radius):
		if mob == exclude:
			continue
		if best == null or mob.global_position.distance_to(center) < best.global_position.distance_to(center):
			best = mob
	return best
