extends Node2D
class_name Player

# ── Constants ─────────────────────────────────────────────────────────────────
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

enum TurboState { NORMAL, TURBO, COOLDOWN }

# ── Identity ──────────────────────────────────────────────────────────────────
var stats: Dictionary  = {}
var team: int          = 0
var player_index: int  = 0
var char_name: String  = ""
var team_color: Color  = Color.WHITE
var is_human_controlled: bool = false
var is_active:  bool   = false
var is_ai:      bool   = false

# ── Per-player fire / streak ──────────────────────────────────────────────────
var consecutive_makes: int = 0
var on_fire: bool          = false

# ── Physics ───────────────────────────────────────────────────────────────────
var z_height: float  = 0.0
var z_vel:    float  = 0.0
var is_jumping: bool = false
var has_ball:   bool = false
var face_dir: Vector2 = Vector2(1.0, 0.0)

# ── Turbo ─────────────────────────────────────────────────────────────────────
var turbo_state: TurboState = TurboState.NORMAL
var turbo_meter: float      = 1.0

# ── Action cooldowns & timers ─────────────────────────────────────────────────
var stun_timer:    float = 0.0
var steal_cooldown: float = 0.0
var shoot_cooldown: float = 0.0
var push_cooldown:     float = 0.0
var block_cooldown:    float = 0.0
var special_cooldown:  float = 0.0
var _hesitation_timer: float = 0.0   # AI: committed-to-shoot countdown
var _committed_shoot:  bool  = false

# ── Knockdown ─────────────────────────────────────────────────────────────────
var is_knocked_down: bool  = false
var knockdown_timer: float = 0.0

# ── Dunk arc ──────────────────────────────────────────────────────────────────
var is_dunking: bool      = false
var dunk_target: Vector2  = Vector2.ZERO
var dunk_arrive_speed: float = 200.0

# ── AI refs ───────────────────────────────────────────────────────────────────
var _ball_ref: Ball = null
var _all_players: Array[Player] = []
var _difficulty: int = 1   # 0 Easy  1 Medium  2 Hard  3 Hotspot

# ── Signals ───────────────────────────────────────────────────────────────────
signal ai_shoot_requested(player: Player)
signal ai_steal_succeeded(thief: Player, victim: Player)
signal ai_push_succeeded(pusher: Player, victim: Player)

# ── Computed ──────────────────────────────────────────────────────────────────
var move_speed: float:
	get:
		var s: float = BASE_SPEED + float(stats.get("speed", 5)) * SPEED_PER_STAT
		return s * (TURBO_MULT if turbo_state == TurboState.TURBO else 1.0)

# ── Setup ─────────────────────────────────────────────────────────────────────
func setup(character_stats: Dictionary, team_index: int, index: int) -> void:
	stats        = character_stats
	team         = team_index
	player_index = index
	char_name    = character_stats.get("name", "Player")
	face_dir     = Vector2(1.0, 0.0) if team == 0 else Vector2(-1.0, 0.0)

# ── Core process ──────────────────────────────────────────────────────────────
func _physics_process(delta: float) -> void:
	_tick_timers(delta)

	if is_knocked_down:
		knockdown_timer -= delta
		if knockdown_timer <= 0.0:
			is_knocked_down = false
		return

	if stun_timer > 0.0:
		return

	_update_turbo(delta)
	_update_z(delta)

	if is_dunking:
		_update_dunk_arc(delta)
	elif is_ai:
		_ai_update(delta)
	elif is_human_controlled and is_active:
		_handle_movement(delta)

func _tick_timers(delta: float) -> void:
	stun_timer       = maxf(0.0, stun_timer - delta)
	steal_cooldown   = maxf(0.0, steal_cooldown - delta)
	shoot_cooldown   = maxf(0.0, shoot_cooldown - delta)
	push_cooldown    = maxf(0.0, push_cooldown - delta)
	block_cooldown   = maxf(0.0, block_cooldown - delta)
	special_cooldown = maxf(0.0, special_cooldown - delta)
	if _hesitation_timer > 0.0:
		_hesitation_timer -= delta
		if _hesitation_timer <= 0.0 and _committed_shoot:
			_committed_shoot = false
			emit_signal("ai_shoot_requested", self)
			shoot_cooldown = 1.8 + randf() * 0.8

# ── Input / movement ──────────────────────────────────────────────────────────
func _handle_movement(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_action_pressed("move_up"):    dir.y -= 1.0
	if Input.is_action_pressed("move_down"):  dir.y += 1.0
	if Input.is_action_pressed("move_left"):  dir.x -= 1.0
	if Input.is_action_pressed("move_right"): dir.x += 1.0
	if dir != Vector2.ZERO:
		position += dir.normalized() * move_speed * delta
		face_dir  = dir.normalized()
	_clamp_to_court()

# ── Turbo ─────────────────────────────────────────────────────────────────────
func _update_turbo(delta: float) -> void:
	# On Fire = unlimited turbo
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
	if is_human_controlled and is_active:
		return Input.is_action_pressed("turbo")
	return false

# ── Jump / Z ──────────────────────────────────────────────────────────────────
func _update_z(delta: float) -> void:
	if z_height > 0.0 or z_vel > 0.0:
		z_vel    -= GRAVITY * delta
		z_height  = maxf(0.0, z_height + z_vel * delta)
		if z_height == 0.0:
			z_vel      = 0.0
			is_jumping = false

func jump() -> void:
	if is_jumping:
		return
	z_vel      = JUMP_VEL
	is_jumping = true

func jump_high() -> void:
	if is_jumping:
		return
	z_vel      = DUNK_JUMP_VEL
	is_jumping = true

# ── Dunk arc (player moves to rim) ───────────────────────────────────────────
func start_dunk(rim: Vector2) -> void:
	is_dunking  = true
	dunk_target = rim
	jump_high()

func _update_dunk_arc(delta: float) -> void:
	var dir := (dunk_target - position)
	if dir.length() > 8.0:
		dir = dir.normalized()
		face_dir = dir
		position += dir * dunk_arrive_speed * delta
		_clamp_to_court()
	# Dunk finishes when we arrive (signal to Game via position proximity)

# ── Push / shove ──────────────────────────────────────────────────────────────
func try_push(all_players: Array[Player]) -> void:
	if push_cooldown > 0.0:
		return
	for p in all_players:
		if p.team == team or p.is_knocked_down:
			continue
		if position.distance_to(p.position) < PUSH_RANGE:
			push_cooldown = 1.8
			emit_signal("ai_push_succeeded", self, p)
			return

# ── Block attempt ─────────────────────────────────────────────────────────────
func try_block() -> void:
	if block_cooldown > 0.0 or is_jumping:
		return
	block_cooldown = 0.8
	jump()

# ── Utility ───────────────────────────────────────────────────────────────────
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

# ── AI ────────────────────────────────────────────────────────────────────────
func _ai_update(delta: float) -> void:
	if _ball_ref == null:
		return

	shoot_cooldown = maxf(shoot_cooldown, 0.0)

	var carrier := _ball_carrier()
	var my_team_has_ball: bool = carrier != null and carrier.team == team

	if has_ball:
		_ai_with_ball(delta)
	elif is_dunking:
		pass  # dunk arc handles movement
	elif my_team_has_ball:
		_ai_support_offense(delta)
	elif _ball_ref.ball_state == Ball.BallState.LOOSE:
		_ai_chase(delta, _ball_ref.ground_pos)
	else:
		_ai_defend(delta, carrier)

func _ai_with_ball(delta: float) -> void:
	var rim := _attack_rim()

	# Steer around defenders with boid avoidance
	var avoid := Vector2.ZERO
	for p in _all_players:
		if p.team == team:
			continue
		var away: Vector2 = position - p.position
		var d: float = away.length()
		if d < 85.0 and d > 0.0:
			avoid += away.normalized() * (85.0 - d) / 85.0

	var goal := (rim - position).normalized()
	var dir  := (goal + avoid * _difficulty_scale() * 1.2).normalized()
	face_dir  = dir
	position += dir * move_speed * delta
	_clamp_to_court()

	if avoid.length() < 0.25 and turbo_meter > 0.5 and turbo_state == TurboState.NORMAL and not on_fire:
		turbo_state = TurboState.TURBO

	var dist_rim := position.distance_to(rim)
	var def_dist := _nearest_opponent_dist()
	var open     := def_dist > 52.0 * (2.0 - _difficulty_scale())

	# Currently committed to shooting — don't change mind
	if _committed_shoot:
		return

	# Heavily defended + high difficulty → look to pass
	if not open and def_dist < 38.0 and shoot_cooldown <= 0.0 and _difficulty >= 2:
		var teammate := _find_open_teammate()
		if teammate != null:
			emit_signal("ai_shoot_requested", self)
			shoot_cooldown = 1.6
			return

	# Shoot decision: commit with a hesitation delay (human-like timing variance)
	if shoot_cooldown <= 0.0 and _hesitation_timer <= 0.0 and dist_rim < 230.0 and (open or dist_rim < 80.0):
		# Probability of deciding to shoot this frame (low — commit once, not every frame)
		var decide_prob: float = 0.004 + clampf((210.0 - dist_rim) / 210.0, 0.0, 1.0) * 0.016 * _difficulty_scale()
		if on_fire:
			decide_prob *= 3.0
		if randf() < decide_prob:
			# Committed — wait for hesitation to expire before actual shoot
			_committed_shoot = true
			# Easier AI hesitates more (0.3–1.0s); Hard AI is quicker (0.05–0.35s)
			var base_hesit: float = ([0.55, 0.35, 0.18, 0.05] as Array[float])[clampi(_difficulty, 0, 3)]
			var rand_range: float = ([0.45, 0.35, 0.22, 0.15] as Array[float])[clampi(_difficulty, 0, 3)]
			_hesitation_timer = base_hesit + randf() * rand_range
			if on_fire:
				_hesitation_timer *= 0.35

func _ai_support_offense(delta: float) -> void:
	var rim    := _attack_rim()
	var side   := 1 if player_index % 2 == 0 else -1
	var from_rim := signf(rim.x - 480.0)  # +1 right rim, -1 left rim

	# Wing positions: spread wide for passing lanes and offensive rebounds
	# Primary wing: 3-point range, wide angle
	# Secondary wing: opposite side, deeper
	var wing_x: float
	var wing_y: float
	if player_index % 2 == 0:
		# Elbow / mid-range on one side
		wing_x = rim.x - from_rim * 160.0
		wing_y = rim.y - 90.0
	else:
		# Corner / wing on opposite side
		wing_x = rim.x - from_rim * 200.0
		wing_y = rim.y + 110.0

	_move_toward(Vector2(wing_x, wing_y), 0.62, delta)

	# Crash the boards hard when shot is in the air
	if _ball_ref.ball_state == Ball.BallState.IN_FLIGHT or _ball_ref.ball_state == Ball.BallState.SCORING:
		var board_spot := rim + Vector2(-from_rim * 55.0, float(side) * 25.0)
		_move_toward(board_spot, 1.0, delta)

func _ai_chase(delta: float, target: Vector2) -> void:
	_move_toward(target, 1.0, delta)

func _ai_defend(delta: float, carrier: Player) -> void:
	if carrier == null:
		# Contest in-flight ball
		if _ball_ref.ball_state == Ball.BallState.IN_FLIGHT or _ball_ref.ball_state == Ball.BallState.DUNKING:
			var d2b := position.distance_to(_ball_ref.ground_pos)
			if d2b < BLOCK_RANGE and not is_jumping and block_cooldown <= 0.0:
				try_block()
		return

	var our_rim  := _defend_rim()
	# Double-team on-fire carrier at Hard+
	var interp   := 0.28 + (_difficulty_scale() - 0.5) * 0.15
	if carrier.on_fire and _difficulty >= 2:
		interp = 0.45
	var interpose: Vector2 = carrier.position.lerp(our_rim, interp)
	_move_toward(interpose, 1.0, delta)
	face_dir = (carrier.position - position).normalized()

	var d := position.distance_to(carrier.position)

	# Steal attempt
	if d < STEAL_RANGE and steal_cooldown <= 0.0 \
			and _ball_ref.ball_state == Ball.BallState.HELD \
			and _ball_ref.holder == carrier:
		_ai_steal_attempt(carrier)

	# Push at Hard+
	if d < PUSH_RANGE and push_cooldown <= 0.0 and _difficulty >= 2 and randf() < 0.004:
		push_cooldown = 2.5
		emit_signal("ai_push_succeeded", self, carrier)

func _ai_steal_attempt(carrier: Player) -> void:
	steal_cooldown = 1.6 + randf() * 0.6
	var my_steal:    float = float(stats.get("steal", 5)) / 10.0
	var their_speed: float = float(carrier.stats.get("speed", 5)) / 10.0
	var chance := my_steal * 0.55 * _difficulty_scale() - their_speed * 0.12
	if randf() < chance:
		emit_signal("ai_steal_succeeded", self, carrier)

func _find_open_teammate() -> Player:
	for p in _all_players:
		if p.team != team or p == self:
			continue
		var near_def := false
		for opp in _all_players:
			if opp.team == team:
				continue
			if opp.position.distance_to(p.position) < 65.0:
				near_def = true
				break
		if not near_def:
			return p
	return null

func _move_toward(target: Vector2, speed_mul: float, delta: float) -> void:
	var d := target - position
	if d.length() > 8.0:
		face_dir = d.normalized()
		position += d.normalized() * move_speed * speed_mul * delta
		_clamp_to_court()

func _difficulty_scale() -> float:
	return [0.5, 0.75, 1.0, 1.3][clampi(_difficulty, 0, 3)]
