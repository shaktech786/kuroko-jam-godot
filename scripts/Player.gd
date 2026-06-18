extends Node2D
class_name Player

# ── Constants ──────────────────────────────────────────────────────────────────
const GRAVITY               := 600.0
const JUMP_VEL              := 320.0
const DUNK_JUMP_VEL         := 420.0
const BASE_SPEED            := 80.0
const SPEED_PER_STAT        := 14.0
const TURBO_MULT            := 1.55
const TURBO_DRAIN           := 0.4
const TURBO_REGEN_NORMAL    := 0.2
const TURBO_REGEN_COOLDOWN  := 0.1
const TURBO_COOLDOWN_THRESH := 0.3
const STEAL_RANGE           := 46.0
const BLOCK_RANGE           := 60.0
const PUSH_RANGE            := 52.0
const ACCEL                 := 1200.0   # velocity ramp-up
const FRICTION              := 1000.0   # velocity bleed-off

enum TurboState { NORMAL, TURBO, COOLDOWN }
enum AiRole     { ENEMY, TEAMMATE }

# ── Identity ───────────────────────────────────────────────────────────────────
var stats:               Dictionary = {}
var team:                int        = 0
var player_index:        int        = 0
var char_name:           String     = ""
var team_color:          Color      = Color.WHITE
var is_human_controlled: bool       = false
var is_active:           bool       = false
var is_ai:               bool       = false
var ai_role:             AiRole     = AiRole.ENEMY

# ── Per-player fire / streak ───────────────────────────────────────────────────
var consecutive_makes: int  = 0
var on_fire:           bool = false

# ── Physics ────────────────────────────────────────────────────────────────────
var velocity:   Vector2 = Vector2.ZERO   # momentum-based movement
var z_height:   float   = 0.0
var z_vel:      float   = 0.0
var is_jumping: bool    = false
var has_ball:   bool    = false
var face_dir:   Vector2 = Vector2(1.0, 0.0)

# ── Turbo ──────────────────────────────────────────────────────────────────────
var turbo_state: TurboState = TurboState.NORMAL
var turbo_meter: float      = 1.0

# ── Action cooldowns ───────────────────────────────────────────────────────────
var stun_timer:      float = 0.0
var steal_cooldown:  float = 0.0
var shoot_cooldown:  float = 0.0
var push_cooldown:   float = 0.0
var block_cooldown:  float = 0.0
var special_cooldown: float = 0.0
var _hesitation_timer: float = 0.0
var _committed_shoot:  bool  = false
var _screen_cooldown:  float = 0.0
var _wander_dir:       Vector2 = Vector2.ZERO
var _wander_timer:     float   = 0.0

# ── Knockdown ──────────────────────────────────────────────────────────────────
var is_knocked_down:  bool  = false
var knockdown_timer:  float = 0.0

# ── Dunk / alley-oop ──────────────────────────────────────────────────────────
var is_dunking:       bool    = false
var dunk_target:      Vector2 = Vector2.ZERO
var dunk_arrive_speed: float  = 200.0
var is_oop_cutting:   bool    = false   # sprinting for an alley-oop catch

# ── Teammate call-for-pass ─────────────────────────────────────────────────────
var pass_requested: bool = false

# ── AI refs ────────────────────────────────────────────────────────────────────
var _ball_ref:    Ball           = null
var _all_players: Array[Player] = []
var _difficulty:  int           = 1

# ── Signals ────────────────────────────────────────────────────────────────────
signal ai_shoot_requested(player: Player)
signal ai_pass_requested(passer: Player, target: Player)
signal ai_steal_succeeded(thief: Player, victim: Player)
signal ai_push_succeeded(pusher: Player, victim: Player)

# ── Computed ───────────────────────────────────────────────────────────────────
var move_speed: float:
	get:
		var s: float = BASE_SPEED + float(stats.get("speed", 5)) * SPEED_PER_STAT
		return s * (TURBO_MULT if turbo_state == TurboState.TURBO else 1.0)

# ── Setup ──────────────────────────────────────────────────────────────────────
func setup(character_stats: Dictionary, team_index: int, index: int) -> void:
	stats        = character_stats
	team         = team_index
	player_index = index
	char_name    = character_stats.get("name", "Player")
	face_dir     = Vector2(1.0, 0.0) if team == 0 else Vector2(-1.0, 0.0)

# ── Core process ───────────────────────────────────────────────────────────────
func _physics_process(delta: float) -> void:
	_tick_timers(delta)

	# Freeze movement during non-playing states but keep z-physics so mid-air players land
	if GameManager.state != GameManager.GameState.PLAYING:
		_update_z(delta)
		velocity = velocity.move_toward(Vector2.ZERO, FRICTION * delta)
		position += velocity * delta
		_clamp_to_court()
		return

	if is_knocked_down:
		knockdown_timer -= delta
		if knockdown_timer <= 0.0:
			is_knocked_down = false
		velocity = velocity.move_toward(Vector2.ZERO, FRICTION * delta)
		return

	if stun_timer > 0.0:
		velocity = velocity.move_toward(Vector2.ZERO, FRICTION * delta)
		position += velocity * delta
		_clamp_to_court()
		return

	_update_turbo(delta)
	_update_z(delta)

	if is_dunking:
		_update_dunk_arc(delta)
	elif is_human_controlled and is_active:
		_handle_movement(delta)
	elif is_ai or (is_human_controlled and not is_active):
		# FIX 0.1: off-ball human teammates run AI too
		_ai_update(delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, FRICTION * delta)
		position += velocity * delta
		_clamp_to_court()

func _tick_timers(delta: float) -> void:
	stun_timer       = maxf(0.0, stun_timer - delta)
	steal_cooldown   = maxf(0.0, steal_cooldown - delta)
	shoot_cooldown   = maxf(0.0, shoot_cooldown - delta)
	push_cooldown    = maxf(0.0, push_cooldown - delta)
	block_cooldown   = maxf(0.0, block_cooldown - delta)
	special_cooldown = maxf(0.0, special_cooldown - delta)
	_screen_cooldown = maxf(0.0, _screen_cooldown - delta)

	if _hesitation_timer > 0.0:
		_hesitation_timer -= delta
		if _hesitation_timer <= 0.0 and _committed_shoot:
			_committed_shoot = false
			emit_signal("ai_shoot_requested", self)
			shoot_cooldown = 1.8 + randf() * 0.8

# ── Input / movement ───────────────────────────────────────────────────────────
func _handle_movement(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_action_pressed("move_up"):    dir.y -= 1.0
	if Input.is_action_pressed("move_down"):  dir.y += 1.0
	if Input.is_action_pressed("move_left"):  dir.x -= 1.0
	if Input.is_action_pressed("move_right"): dir.x += 1.0
	if dir != Vector2.ZERO:
		face_dir = dir.normalized()
	_apply_movement(dir, 1.0, delta)

# ── Velocity-based mover (shared by human + AI) ────────────────────────────────
func _apply_movement(dir: Vector2, speed_mul: float, delta: float) -> void:
	var desired: Vector2 = dir.normalized() * move_speed * speed_mul if dir.length() > 0.01 else Vector2.ZERO
	if desired.length() > 0.01:
		velocity = velocity.move_toward(desired, ACCEL * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, FRICTION * delta)
	position += velocity * delta
	_clamp_to_court()

# ── Turbo ──────────────────────────────────────────────────────────────────────
func _update_turbo(delta: float) -> void:
	if on_fire:
		turbo_meter = 1.0
		turbo_state = TurboState.TURBO if _wants_turbo() else TurboState.NORMAL
		return
	match turbo_state:
		TurboState.NORMAL:
			turbo_meter = minf(1.0, turbo_meter + TURBO_REGEN_NORMAL * delta)
			if turbo_meter > 0.1 and _wants_turbo():
				turbo_state = TurboState.TURBO
		TurboState.TURBO:
			turbo_meter -= TURBO_DRAIN * delta
			if turbo_meter <= 0.0:
				turbo_meter = 0.0
				turbo_state = TurboState.COOLDOWN
		TurboState.COOLDOWN:
			turbo_meter = minf(1.0, turbo_meter + TURBO_REGEN_COOLDOWN * delta)
			if turbo_meter >= TURBO_COOLDOWN_THRESH:
				turbo_state = TurboState.NORMAL

func _wants_turbo() -> bool:
	return is_human_controlled and is_active and Input.is_action_pressed("turbo")

# ── Jump / Z ───────────────────────────────────────────────────────────────────
func _update_z(delta: float) -> void:
	if z_height > 0.0 or z_vel > 0.0:
		z_vel    -= GRAVITY * delta
		z_height  = maxf(0.0, z_height + z_vel * delta)
		if z_height == 0.0:
			z_vel      = 0.0
			is_jumping = false

func jump() -> void:
	if is_jumping: return
	z_vel      = JUMP_VEL
	is_jumping = true

func jump_high() -> void:
	if is_jumping: return
	z_vel      = DUNK_JUMP_VEL
	is_jumping = true

# ── Dunk arc ───────────────────────────────────────────────────────────────────
func start_dunk(rim: Vector2) -> void:
	is_dunking  = true
	dunk_target = rim
	jump_high()

func _update_dunk_arc(delta: float) -> void:
	var dir := dunk_target - position
	if dir.length() > 8.0:
		face_dir = dir.normalized()
		_apply_movement(dir.normalized(), 1.0, delta)
	else:
		velocity = Vector2.ZERO

# ── Push / block ───────────────────────────────────────────────────────────────
func try_push(all_players: Array[Player]) -> void:
	if push_cooldown > 0.0: return
	for p in all_players:
		if p.team == team or p.is_knocked_down: continue
		if position.distance_to(p.position) < PUSH_RANGE:
			push_cooldown = 1.8
			emit_signal("ai_push_succeeded", self, p)
			return

func try_block() -> void:
	if block_cooldown > 0.0 or is_jumping: return
	jump()  # I-09: cooldown set by _check_block_attempt after roll, not here

# ── Utility ────────────────────────────────────────────────────────────────────
func _clamp_to_court() -> void:
	position.x = clampf(position.x, 50.0, 910.0)
	position.y = clampf(position.y, 110.0, 430.0)

func _nearest_opponent_dist() -> float:
	var best := 9999.0
	for p in _all_players:
		if p.team != team:
			best = minf(best, position.distance_to(p.position))
	return best

func _attack_rim() -> Vector2:
	return Vector2(860.0, 275.0) if team == 0 else Vector2(100.0, 275.0)

func _defend_rim() -> Vector2:
	return Vector2(100.0, 275.0) if team == 0 else Vector2(860.0, 275.0)

func _ball_carrier() -> Player:
	if _ball_ref == null or _ball_ref.ball_state != Ball.BallState.HELD:
		return null
	return _ball_ref.holder as Player

func _difficulty_scale() -> float:
	return ([0.5, 0.75, 1.0, 1.3] as Array[float])[clampi(_difficulty, 0, 3)]

# ── AI top-level ───────────────────────────────────────────────────────────────
func _ai_update(delta: float) -> void:
	if _ball_ref == null:
		return

	var carrier        := _ball_carrier()
	var my_team_has_ball: bool = carrier != null and carrier.team == team

	# Fast break mode
	if GameManager.fast_break_team == team and GameManager.fast_break_timer > 0.0:
		_ai_fast_break(delta, my_team_has_ball)
		return

	if has_ball:
		_ai_with_ball(delta)
	elif is_dunking:
		pass  # handled by _update_dunk_arc
	elif is_oop_cutting:
		# I-16: keep sprinting to the rim even while ball is in PASSING state
		var rim := _attack_rim()
		var from_rim := signf(rim.x - 480.0)
		_move_toward(rim + Vector2(-from_rim * 35.0, 0.0), 1.0, delta)
	elif _ball_ref.ball_state == Ball.BallState.IN_FLIGHT or \
			_ball_ref.ball_state == Ball.BallState.DUNKING or \
			_ball_ref.ball_state == Ball.BallState.SCORING:
		_ai_rebound(delta)
	elif my_team_has_ball:
		_ai_support_offense(delta)
	elif _ball_ref.ball_state == Ball.BallState.LOOSE:
		_ai_chase(delta, _ball_ref.ground_pos)
	else:
		_ai_defend(delta, carrier)

# ── AI: with ball ──────────────────────────────────────────────────────────────
func _ai_with_ball(delta: float) -> void:
	var rim  := _attack_rim()
	var goal := (rim - position).normalized()

	var avoid := Vector2.ZERO
	for p in _all_players:
		if p.team == team: continue
		var away: Vector2 = position - p.position
		var d: float = away.length()
		if d < 85.0 and d > 0.0:
			avoid += away.normalized() * (85.0 - d) / 85.0

	# Wander: low-difficulty AI dribbles imprecisely instead of beelining to rim
	_wander_timer -= delta
	if _wander_timer <= 0.0:
		_wander_timer = randf_range(0.35, 0.75)
		_wander_dir   = Vector2(randf_range(-1.0, 1.0), randf_range(-0.6, 0.6)).normalized()
	var wander_strength: float = maxf(0.0, 0.70 - _difficulty_scale() * 0.55)
	var dir := (goal + avoid * _difficulty_scale() * 1.2 + _wander_dir * wander_strength).normalized()
	face_dir  = dir

	# Speed scales with difficulty — Easy AI is noticeably slower
	var move_scale: float = ([0.62, 0.78, 0.93, 1.0] as Array[float])[clampi(_difficulty, 0, 3)]
	_apply_movement(dir, move_scale, delta)

	# Only Hard/Hotspot AI uses turbo offensively
	if avoid.length() < 0.25 and turbo_meter > 0.5 and turbo_state == TurboState.NORMAL and not on_fire and _difficulty >= 2:
		turbo_state = TurboState.TURBO

	# I-04: human ball-holders (switched away from) drive but don't auto-shoot
	if is_human_controlled and not is_ai:
		if shoot_cooldown <= 0.0:
			for p in _all_players:
				if p.team != team or p == self: continue
				if p.pass_requested:
					emit_signal("ai_pass_requested", self, p)
					shoot_cooldown = 1.2
					return
		return

	var dist_rim := position.distance_to(rim)
	var def_dist := _nearest_opponent_dist()
	var open     := def_dist > 52.0 * (2.0 - _difficulty_scale())

	if _committed_shoot:
		return

	# Check if a teammate is calling for the ball and is open
	if shoot_cooldown <= 0.0 and _difficulty >= 1:
		for p in _all_players:
			if p.team != team or p == self: continue
			if p.pass_requested:
				var p_def_dist: float = 9999.0
				for opp in _all_players:
					if opp.team == team: continue
					p_def_dist = minf(p_def_dist, opp.position.distance_to(p.position))
				if p_def_dist > 50.0:
					emit_signal("ai_pass_requested", self, p)
					shoot_cooldown = 1.2
					return

	# Pass when heavily defended and a teammate is open (I-11: lowered from >= 2 to >= 1)
	if not open and def_dist < 38.0 and shoot_cooldown <= 0.0 and _difficulty >= 1:
		var teammate := _find_open_teammate()
		if teammate != null:
			emit_signal("ai_pass_requested", self, teammate)
			shoot_cooldown = 1.6
			return

	# Shot clock panic — ramp up decision probability
	var shot_clock_mul := 1.0
	if GameManager.shot_clock < 5.0:
		shot_clock_mul = clampf(6.0 - GameManager.shot_clock, 1.0, 5.0)
	if GameManager.shot_clock < 2.0 and not _committed_shoot and shoot_cooldown <= 0.0:
		_committed_shoot = true
		_hesitation_timer = 0.05
		return

	# I-11: raised base decide_prob from 0.004 → 0.008 so AI acts faster
	if shoot_cooldown <= 0.0 and _hesitation_timer <= 0.0 and dist_rim < 230.0 and (open or dist_rim < 80.0):
		var decide_prob: float = (0.008 + clampf((210.0 - dist_rim) / 210.0, 0.0, 1.0) * 0.016 * _difficulty_scale()) * shot_clock_mul
		if on_fire:
			decide_prob *= 3.5
		elif consecutive_makes == 2:
			decide_prob *= 1.6  # heating up — look for your shot
		if randf() < decide_prob:
			_committed_shoot  = true
			var base_h: float = ([0.55, 0.35, 0.18, 0.05] as Array[float])[clampi(_difficulty, 0, 3)]
			var rand_h: float = ([0.45, 0.35, 0.22, 0.15] as Array[float])[clampi(_difficulty, 0, 3)]
			_hesitation_timer = (base_h + randf() * rand_h) * (0.35 if on_fire else 1.0)

# ── AI: support offense ────────────────────────────────────────────────────────
func _ai_support_offense(delta: float) -> void:
	if ai_role == AiRole.TEAMMATE:
		_ai_teammate_offense(delta)
	else:
		_ai_enemy_support(delta)

func _ai_teammate_offense(delta: float) -> void:
	var carrier := _ball_carrier()
	var rim     := _attack_rim()
	var from_rim := signf(rim.x - 480.0)

	# Sprinting for alley-oop catch
	if is_oop_cutting:
		_move_toward(rim + Vector2(-from_rim * 35.0, 0.0), 1.0, delta)
		return

	# Determine a smart open spot on the opposite side from the carrier's drive
	var open_spot: Vector2
	if carrier != null:
		var side_sign: float = -1.0 if (carrier.position.y - 275.0) > 0.0 else 1.0
		open_spot = Vector2(rim.x - from_rim * 175.0, rim.y + side_sign * 95.0)
	else:
		var side: float = 1.0 if player_index % 2 == 0 else -1.0
		open_spot = Vector2(rim.x - from_rim * 175.0, rim.y + side * 95.0)

	# Relocate if a defender is within 55px of our spot
	for p in _all_players:
		if p.team == team: continue
		if p.position.distance_to(open_spot) < 55.0:
			var away: Vector2 = (open_spot - p.position).normalized()
			open_spot += away * 70.0

	_move_toward(open_spot, 0.68, delta)

	# Backdoor cut: if our defender is ball-watching, cut to the rim
	if carrier != null:
		for p in _all_players:
			if p.team == team: continue
			if p.position.distance_to(position) < 85.0:
				var watching: bool = p.face_dir.dot((carrier.position - p.position).normalized()) > 0.65
				if watching and position.distance_to(rim) < 240.0:
					_move_toward(rim + Vector2(-from_rim * 40.0, 0.0), 1.0, delta)
					return

	# Screen for carrier
	if carrier != null and _screen_cooldown <= 0.0 and carrier.position.distance_to(position) < 160.0:
		for opp in _all_players:
			if opp.team == team: continue
			if opp.position.distance_to(carrier.position) < 80.0:
				# Move to screen spot between opp and carrier
				var screen_spot: Vector2 = opp.position + (opp.position - carrier.position).normalized() * 22.0
				if position.distance_to(screen_spot) < 80.0:
					_move_toward(screen_spot, 0.8, delta)
					if position.distance_to(screen_spot) < 20.0:
						_screen_cooldown = 4.0
						# After screen, roll to rim
						is_oop_cutting = false  # use normal cut, not oop
				break

	# Crash boards on shot
	if _ball_ref.ball_state == Ball.BallState.IN_FLIGHT or _ball_ref.ball_state == Ball.BallState.SCORING:
		_move_toward(rim + Vector2(-from_rim * 55.0, 0.0), 1.0, delta)

func _ai_enemy_support(delta: float) -> void:
	var rim      := _attack_rim()
	var from_rim := signf(rim.x - 480.0)
	var side     := 1 if player_index % 2 == 0 else -1
	var wing_x: float = rim.x - from_rim * (160.0 if player_index % 2 == 0 else 200.0)
	var wing_y: float = rim.y + float(side) * (90.0 if player_index % 2 == 0 else 110.0)
	_move_toward(Vector2(wing_x, wing_y), 0.62, delta)
	if _ball_ref.ball_state == Ball.BallState.IN_FLIGHT or _ball_ref.ball_state == Ball.BallState.SCORING:
		_move_toward(rim + Vector2(-from_rim * 55.0, float(side) * 25.0), 1.0, delta)

# ── AI: defense ────────────────────────────────────────────────────────────────
func _ai_defend(delta: float, carrier: Player) -> void:
	if ai_role == AiRole.TEAMMATE:
		_ai_teammate_defense(delta, carrier)
	else:
		_ai_enemy_defense(delta, carrier)

func _ai_teammate_defense(delta: float, carrier: Player) -> void:
	var our_rim := _defend_rim()

	# Find the enemy without the ball to guard man-to-man
	var my_man: Player = null
	for p in _all_players:
		if p.team == team or p == carrier: continue
		my_man = p
		break

	# Help rotation: if carrier is beating into the paint, rotate
	if carrier != null and carrier.position.distance_to(our_rim) < 130.0:
		var interpose: Vector2 = carrier.position.lerp(our_rim, 0.38)
		_move_toward(interpose, 1.0, delta)
		face_dir = (carrier.position - position).normalized()
		var d := position.distance_to(carrier.position)
		if d < STEAL_RANGE and steal_cooldown <= 0.0 and _ball_ref.holder == carrier:
			_ai_steal_attempt(carrier)
		if d < BLOCK_RANGE and not is_jumping and _ball_ref.ball_state == Ball.BallState.IN_FLIGHT:
			try_block()
		return

	# Man-to-man on the off-ball enemy
	if my_man != null:
		var interpose: Vector2 = my_man.position.lerp(our_rim, 0.22)
		_move_toward(interpose, 1.0, delta)
		face_dir = (my_man.position - position).normalized()
		var d := position.distance_to(my_man.position)
		# Kuroko's elite steal stat (10) — jump passing lanes
		if carrier != null and d < STEAL_RANGE * 1.3 and steal_cooldown <= 0.0 and \
				_ball_ref.ball_state == Ball.BallState.HELD and _ball_ref.holder != my_man:
			# Intercept pass opportunity — aggressive
			if randf() < float(stats.get("steal", 5)) / 10.0 * 0.4:
				var to_carrier: Vector2 = carrier.position - my_man.position
				if to_carrier.length() > 0.0 and position.distance_to(
						my_man.position + to_carrier.normalized() * 40.0) < 50.0:
					_ai_steal_attempt(my_man)

func _ai_enemy_defense(delta: float, carrier: Player) -> void:
	if carrier == null:
		if _ball_ref.ball_state == Ball.BallState.IN_FLIGHT or _ball_ref.ball_state == Ball.BallState.DUNKING:
			var d2b := position.distance_to(_ball_ref.ground_pos)
			if d2b < BLOCK_RANGE and not is_jumping and block_cooldown <= 0.0:
				try_block()
		return

	var our_rim := _defend_rim()
	var interp  := 0.28 + (_difficulty_scale() - 0.5) * 0.15

	# Trap coordination: on fire carrier or near rim — one defender traps, other covers off-ball
	var dist_carrier_rim := carrier.position.distance_to(our_rim)
	if (carrier.on_fire or dist_carrier_rim < 110.0) and _difficulty >= 2:
		var partner: Player = null
		for p in _all_players:
			if p.team == team and p != self and p.is_ai:
				partner = p
				break
		if partner != null:
			var i_am_closer: bool = position.distance_to(carrier.position) <= partner.position.distance_to(carrier.position)
			if i_am_closer:
				interp = 0.55  # I trap the carrier aggressively
			else:
				# I deny the off-ball pass — guard the open teammate
				for opp in _all_players:
					if opp.team == team or opp == carrier: continue
					var deny_spot: Vector2 = opp.position.lerp(our_rim, 0.18)
					_move_toward(deny_spot, 1.0, delta)
					face_dir = (carrier.position - position).normalized()
					var ds := position.distance_to(opp.position)
					if ds < STEAL_RANGE and steal_cooldown <= 0.0:
						_ai_steal_attempt(opp)
					return
		else:
			interp = 0.45

	var interpose: Vector2 = carrier.position.lerp(our_rim, interp)
	var def_speed: float = ([0.55, 0.72, 0.92, 1.0] as Array[float])[clampi(_difficulty, 0, 3)]
	_move_toward(interpose, def_speed, delta)
	face_dir = (carrier.position - position).normalized()

	var d := position.distance_to(carrier.position)
	if d < STEAL_RANGE and steal_cooldown <= 0.0 and \
			_ball_ref.ball_state == Ball.BallState.HELD and _ball_ref.holder == carrier:
		_ai_steal_attempt(carrier)
	if d < PUSH_RANGE and push_cooldown <= 0.0 and _difficulty >= 2 and randf() < 0.004:
		push_cooldown = 2.5
		emit_signal("ai_push_succeeded", self, carrier)

# ── AI: fast break ─────────────────────────────────────────────────────────────
func _ai_fast_break(delta: float, my_team_has_ball: bool) -> void:
	var rim := _attack_rim()
	var fb_speed: float = ([0.65, 0.80, 0.95, 1.0] as Array[float])[clampi(_difficulty, 0, 3)]
	if has_ball:
		_move_toward(rim, fb_speed, delta)
		if turbo_meter > 0.3 and turbo_state == TurboState.NORMAL and _difficulty >= 2:
			turbo_state = TurboState.TURBO
		if position.distance_to(rim) < 160.0 and shoot_cooldown <= 0.0 and not _committed_shoot:
			_committed_shoot  = true
			_hesitation_timer = 0.08
	elif my_team_has_ball:
		var lane_offsets: Array[float] = [-70.0, 70.0, -120.0, 120.0]
		var side_offset: float = lane_offsets[clampi(player_index, 0, 3)]
		var from_rim := signf(rim.x - 480.0)
		var ahead: Vector2 = rim + Vector2(-from_rim * 45.0, side_offset)
		_move_toward(ahead, fb_speed, delta)
		if turbo_meter > 0.3 and turbo_state == TurboState.NORMAL and _difficulty >= 2:
			turbo_state = TurboState.TURBO
	else:
		var def_rim := _defend_rim()
		var back_spot := def_rim + Vector2(signf(480.0 - def_rim.x) * 80.0, float(player_index % 2 == 0) * 40.0 - 20.0)
		_move_toward(back_spot, fb_speed, delta)
		if turbo_meter > 0.3 and turbo_state == TurboState.NORMAL and _difficulty >= 2:
			turbo_state = TurboState.TURBO

# ── AI: rebound ────────────────────────────────────────────────────────────────
func _ai_rebound(delta: float) -> void:
	var shooter_team: int = _ball_ref.last_touched_team
	var rebound_rim: Vector2
	var speed_mul: float
	if shooter_team == team:
		# Offensive rebound — crash the attack basket
		rebound_rim = _attack_rim()
		speed_mul = 1.0
	else:
		# Defensive rebound — box out at our basket
		rebound_rim = _defend_rim()
		speed_mul = ([0.55, 0.72, 0.92, 1.0] as Array[float])[clampi(_difficulty, 0, 3)]
	var from_rim := signf(rebound_rim.x - 480.0)
	var side := (1.0 if player_index % 2 == 0 else -1.0)
	var board_spot := rebound_rim + Vector2(-from_rim * 45.0, side * 35.0)
	_move_toward(board_spot, speed_mul, delta)

# ── Helpers ────────────────────────────────────────────────────────────────────
func _ai_chase(delta: float, target: Vector2) -> void:
	_move_toward(target, 1.0, delta)

func _ai_steal_attempt(target: Player) -> void:
	steal_cooldown = 1.6 + randf() * 0.6
	var my_steal:    float = float(stats.get("steal", 5)) / 10.0
	var their_speed: float = float(target.stats.get("speed", 5)) / 10.0
	var chance := maxf(0.0, my_steal * 0.55 * _difficulty_scale() - their_speed * 0.12)
	if randf() < chance:
		emit_signal("ai_steal_succeeded", self, target)

func _find_open_teammate() -> Player:
	for p in _all_players:
		if p.team != team or p == self: continue
		# Must be on the attacking half, not behind own basket
		var in_front: bool = (team == 0 and p.position.x > 250.0) or \
			(team == 1 and p.position.x < 710.0)
		if not in_front:
			continue
		var near_def := false
		for opp in _all_players:
			if opp.team == team: continue
			if opp.position.distance_to(p.position) < 65.0:
				near_def = true
				break
		if not near_def:
			return p
	return null

func _move_toward(target: Vector2, speed_mul: float, delta: float) -> void:
	var d := target - position
	if d.length() > 12.0:
		face_dir = d.normalized()
		_apply_movement(d.normalized(), speed_mul, delta)
	else:
		_apply_movement(Vector2.ZERO, 1.0, delta)
