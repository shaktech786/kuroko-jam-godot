extends Node
## Centralised shot-probability calculator — single source of truth for both
## human and AI shots. Every shoot() / dunk() call routes through here.

func calc_chance(shooter: Player, rim: Vector2, all_players: Array[Player]) -> float:
	var dist := shooter.position.distance_to(rim)
	# Base: 80% from under the basket, falls off with distance
	var chance := 0.80 - clampf(dist / 700.0, 0.0, 0.55)
	# Shoot stat shifts ±20%
	chance += (float(shooter.stats.get("shoot", 5)) - 5.0) * 0.04
	# Hot-hand streak bonus before full On Fire
	if shooter.consecutive_makes == 1:
		chance += 0.05
	elif shooter.consecutive_makes == 2:
		chance += 0.13
	# Height contest: cap coefficient at 0.30 (was 0.40) so short shooters stay viable (I-14)
	var shooter_h: float = shooter.stats.get("height", 1.0)
	for p in all_players:
		if p.team == shooter.team:
			continue
		var d := p.position.distance_to(shooter.position)
		if d < 70.0:
			var defender_h: float = p.stats.get("height", 1.0)
			var height_ratio: float = clampf(defender_h / maxf(shooter_h, 0.01), 0.5, 2.0)
			var block_power: float = float(p.stats.get("block", 5)) / 10.0
			chance -= (1.0 - d / 70.0) * 0.30 * block_power * height_ratio
	# On fire: near-automatic — raise floor dramatically
	if shooter.on_fire:
		chance = maxf(chance, 0.90) + 0.06
		return clampf(chance, 0.90, 0.99)
	# Comeback modifier: scale by difficulty so Easy mode feels less rubber-banded (I-07)
	var diff: int = int(GameManager.match_config.get("difficulty", 1))
	var comeback_scale: float = ([0.3, 0.6, 1.0, 1.5] as Array[float])[clampi(diff, 0, 3)]
	var my_score:    int = GameManager.score[shooter.team]
	var their_score: int = GameManager.score[1 - shooter.team]
	var score_diff: int = my_score - their_score
	if score_diff < -4:
		# Trailing by more than 4: up to +18% boost (scaled by difficulty)
		chance += minf(0.18, float(-score_diff - 4) * 0.025) * comeback_scale
	elif score_diff > 4:
		# Leading by more than 4: up to -8% suppression
		var suppress := minf(0.08, float(score_diff - 4) * 0.012) * comeback_scale
		# Human player not suppressed on Easy/Medium — don't punish skill (I-07)
		if shooter.is_human_controlled and diff < 2:
			suppress = 0.0
		chance -= suppress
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
