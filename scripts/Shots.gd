extends Node
## Centralised shot-probability calculator — single source of truth for both
## human and AI shots. Every shoot() / dunk() call routes through here.

func calc_chance(shooter: Player, rim: Vector2, all_players: Array[Player]) -> float:
	var dist := shooter.position.distance_to(rim)
	# Base: 80% from under the basket, falls off with distance
	var chance := 0.80 - clampf(dist / 700.0, 0.0, 0.55)
	# Shoot stat shifts ±20 %
	chance += (float(shooter.stats.get("shoot", 5)) - 5.0) * 0.04
	# Hot-hand streak bonus before full On Fire
	if shooter.consecutive_makes == 1:
		chance += 0.05
	elif shooter.consecutive_makes == 2:
		chance += 0.12
	# Height advantage: tall shooter shoots over short defenders
	var shooter_h: float = shooter.stats.get("height", 1.0)
	for p in all_players:
		if p.team == shooter.team:
			continue
		var d := p.position.distance_to(shooter.position)
		if d < 70.0:
			var defender_h: float = p.stats.get("height", 1.0)
			var height_ratio: float = clampf(defender_h / maxf(shooter_h, 0.01), 0.5, 2.0)
			var block_power: float = float(p.stats.get("block", 5)) / 10.0
			chance -= (1.0 - d / 70.0) * 0.40 * block_power * height_ratio
	# On fire overrides everything — near-automatic
	if shooter.on_fire:
		chance = maxf(chance, 0.85) + 0.10
	return clampf(chance, 0.06, 0.97)

func calc_dunk_chance(dunker: Player, rim: Vector2, all_players: Array[Player]) -> float:
	var base := 0.95 + (float(dunker.stats.get("dunk", 5)) - 5.0) * 0.01
	for p in all_players:
		if p.team == dunker.team:
			continue
		var d := p.position.distance_to(rim)
		if d < 85.0:
			var block_power: float = float(p.stats.get("block", 5)) / 10.0
			var height_bonus: float = p.stats.get("height", 1.0)
			base -= block_power * height_bonus * 0.45 * (1.0 - d / 85.0)
	if dunker.on_fire:
		return 1.0
	return clampf(base, 0.15, 0.99)
