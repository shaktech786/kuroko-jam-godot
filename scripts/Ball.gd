extends Node2D
class_name Ball

const GRAVITY          := 600.0
const HORIZONTAL_SPEED := 340.0
const DUNK_SPEED       := 240.0
const PASS_SPEED       := 520.0
const BOUNCE_DAMPEN    := 0.48
const RIM_HEIGHT       := 80.0
const RIM_RADIUS       := 22.0
const MAX_RIM_BOUNCES  := 5
const SCORING_DURATION := 0.45  # seconds ball takes to drop through net

const COURT_LEFT:   float = 14.0   # extended past backboard so bounce fires before out-of-court
const COURT_RIGHT:  float = 946.0  # same — BOARD_LEFT/RIGHT must be inside these
const COURT_TOP:    float = 115.0
const COURT_BOTTOM: float = 435.0

const BOARD_LEFT:      float = 22.0
const BOARD_RIGHT:     float = 938.0
const BOARD_Y_RANGE:   float = 40.0
const THREE_POINT_DIST: float = 185.0   # shared by scoring + announce

enum BallState { HELD, IN_FLIGHT, DUNKING, LOOSE, DEAD, PASSING, SCORING }

var ball_state: BallState = BallState.LOOSE
var ground_pos:   Vector2 = Vector2(480, 270)
var z_height:     float   = 0.0
var z_vel:        float   = 0.0
var direction:    Vector2 = Vector2.ZERO
var target_rim:   Vector2 = Vector2.ZERO
var rim_bounces:  int     = 0
var _will_score:  bool    = false
var _miss_emitted: bool   = false
var _shot_dist:   float   = 0.0   # recorded at shoot time for 3pt check
var _arc_mod:     float   = 1.0   # random arc height variance (0.85–1.2)

# SCORING state
var _scoring_team:    int   = 0
var _scoring_pts:     int   = 0
var _scoring_is_dunk: bool  = false
var _scoring_timer:   float = 0.0

var _dribble_t: float = 0.0

var _is_oop: bool = false  # true during alley-oop lob

var holder:            Player = null
var pass_target:       Player = null
var last_shooter:      Player = null
var last_touched_team: int    = -1

signal basket_scored(team: int, points: int, is_dunk: bool, scorer: Player)
signal basket_missed_shot(scorer: Player)
signal ball_caught(receiver: Player)  # fired when a normal pass is caught

# ── Public API ────────────────────────────────────────────────────────────────

func pickup(player: Player) -> void:
	holder            = player
	last_touched_team = player.team
	ball_state        = BallState.HELD
	player.has_ball   = true

func shoot(from_pos: Vector2, from_z: float, rim_pos: Vector2, make_chance: float = 0.65, shooter: Player = null) -> void:
	last_shooter = shooter if shooter != null else holder
	if holder:
		holder.has_ball = false
		holder = null
	ground_pos   = from_pos
	z_height     = from_z
	target_rim   = rim_pos
	_shot_dist   = from_pos.distance_to(rim_pos)
	direction    = (rim_pos - from_pos).normalized()
	_arc_mod     = randf_range(0.88, 1.18)   # shot-to-shot arc variance
	var dist := _shot_dist
	var ft   := dist / HORIZONTAL_SPEED
	# Arc modifier: taller arc is harder to block but slightly less accurate
	z_vel        = ((RIM_HEIGHT - from_z) / ft + 0.5 * GRAVITY * ft) * _arc_mod
	ball_state   = BallState.IN_FLIGHT
	rim_bounces  = 0
	_will_score  = randf() < make_chance
	_miss_emitted = false
	if last_shooter:
		last_touched_team = last_shooter.team

func dunk(from_pos: Vector2, from_z: float, rim_pos: Vector2, make_chance: float = 0.97, shooter: Player = null) -> void:
	last_shooter = shooter if shooter != null else holder
	if holder:
		holder.has_ball = false
		holder = null
	ground_pos  = from_pos
	z_height    = from_z
	target_rim  = rim_pos
	_shot_dist  = from_pos.distance_to(rim_pos)
	direction   = (rim_pos - from_pos).normalized()
	var dist    := _shot_dist
	var ft: float = maxf(0.3, dist / DUNK_SPEED)
	z_vel       = (RIM_HEIGHT + 80.0 - from_z) / ft + 0.5 * GRAVITY * ft
	ball_state  = BallState.DUNKING
	rim_bounces = 0
	_will_score = randf() < make_chance
	_miss_emitted = false
	if last_shooter:
		last_touched_team = last_shooter.team

func pass_to(from_pos: Vector2, from_z: float, target: Player, passer: Player = null) -> void:
	if passer != null:
		last_touched_team = passer.team
	elif holder != null:
		last_touched_team = holder.team
	if holder:
		holder.has_ball = false
		holder = null
	ground_pos  = from_pos
	z_height    = from_z
	pass_target = target
	_is_oop     = false
	direction   = (target.position - from_pos).normalized()
	ball_state  = BallState.PASSING

# High-arc lob for alley-oops — pass_target sprints to catch near the rim
func lob_to(from_pos: Vector2, from_z: float, target: Player, rim_pos: Vector2, passer: Player = null) -> void:
	if passer != null:
		last_touched_team = passer.team
	elif holder != null:
		last_touched_team = holder.team
	if holder:
		holder.has_ball = false
		holder = null
	ground_pos   = from_pos
	z_height     = from_z
	pass_target  = target
	target_rim   = rim_pos
	last_shooter = passer
	_is_oop      = true
	# Aim for a spot between target's current pos and the rim
	var aim: Vector2 = target.position.lerp(rim_pos, 0.60)
	direction = (aim - from_pos).normalized()
	z_vel     = 500.0
	ball_state = BallState.PASSING
	rim_bounces = 0
	_will_score   = true
	_miss_emitted = false

func deflect(deflector: Player) -> void:
	# I-05: clear OOP cutter so they don't run to rim on a deflected lob
	if pass_target != null and pass_target.is_oop_cutting:
		pass_target.is_oop_cutting = false
	pass_target       = null
	last_touched_team = deflector.team
	_will_score       = false
	z_vel             = absf(z_vel) * 0.6 + 80.0
	direction         = (direction * -0.6 + Vector2(randf_range(-1.0, 1.0), randf_range(-0.5, 0.5))).normalized()
	ball_state        = BallState.IN_FLIGHT
	rim_bounces       = 0
	if not _miss_emitted and last_shooter != null:
		emit_signal("basket_missed_shot", last_shooter)
		_miss_emitted = true

# ── Physics ───────────────────────────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	match ball_state:
		BallState.HELD:    _simulate_held(delta)
		BallState.IN_FLIGHT: _simulate_flight(delta)
		BallState.DUNKING: _simulate_dunk(delta)
		BallState.PASSING: _simulate_pass(delta)
		BallState.LOOSE:   _simulate_loose(delta)
		BallState.SCORING: _simulate_scoring(delta)

func _simulate_held(delta: float) -> void:
	if holder == null:
		ball_state = BallState.LOOSE
		return
	_dribble_t += delta * 8.0
	var moving: bool = holder.velocity.length() > 10.0 or holder.is_ai
	var dribble_z: float = 0.0
	if moving:
		dribble_z = maxf(0.0, sin(_dribble_t) * 14.0)
	ground_pos = holder.position
	z_height   = holder.z_height + 20.0 + dribble_z

func _simulate_flight(delta: float) -> void:
	z_vel      -= GRAVITY * delta
	z_height   += z_vel * delta
	ground_pos += direction * HORIZONTAL_SPEED * delta

	if _check_backboard():
		return

	var dist_rim := ground_pos.distance_to(target_rim)

	# Rim hit: descending through the rim zone — widen z window for high-arc shots
	if dist_rim < RIM_RADIUS and z_vel <= 20.0 and z_height > 30.0 and z_height < RIM_HEIGHT + 55.0:
		_on_rim_hit()
		return

	# Overshot before any bounce
	if rim_bounces == 0:
		var past := (ground_pos - target_rim).dot(direction)
		if past > RIM_RADIUS * 2.5:
			_emit_miss_if_needed()
			_to_loose()
			return

	# After bounce: wander out if too far
	if rim_bounces > 0 and dist_rim > 110.0:
		_to_loose()
		return

	if z_height <= 0.0:
		_to_loose()
		return

	if _out_of_court():
		_to_loose()

func _simulate_dunk(delta: float) -> void:
	z_vel    -= GRAVITY * delta
	z_height  = maxf(0.0, z_height + z_vel * delta)
	ground_pos += direction * DUNK_SPEED * delta

	if ground_pos.distance_to(target_rim) < RIM_RADIUS * 1.6:
		if _will_score:
			_begin_scoring(true)
		else:
			_emit_miss_if_needed()
			_to_loose()
		return

	if z_height <= 0.0 or _out_of_court():
		_emit_miss_if_needed()
		_to_loose()

func _simulate_pass(delta: float) -> void:
	if pass_target == null:
		_is_oop = false
		_to_loose()
		return

	if _is_oop:
		# Alley-oop lob: ballistic arc with gravity
		z_vel    -= GRAVITY * delta
		z_height += z_vel * delta
		ground_pos += direction * (PASS_SPEED * 0.52) * delta
		# Bail if target gets stunned/knocked down mid-lob
		if pass_target.is_knocked_down or pass_target.stun_timer > 0.0:
			_is_oop = false
			_to_loose()
			return
		# Catch when target is close and ball is catchable height
		if pass_target.position.distance_to(ground_pos) < 68.0 and z_height < 140.0 and z_height > 0.0:
			_is_oop = false
			pickup(pass_target)
			pass_target = null
			return
		z_height = maxf(0.0, z_height)
		if z_height <= 0.0 or _out_of_court():
			_is_oop = false
			_to_loose()
		return

	# Normal pass: lead the receiver using their velocity
	var lead_time: float = maxf(0.05, ground_pos.distance_to(pass_target.position) / PASS_SPEED)
	var lead_pos: Vector2 = pass_target.position + pass_target.velocity * lead_time * 0.55
	lead_pos.x = clampf(lead_pos.x, COURT_LEFT + 20.0, COURT_RIGHT - 20.0)
	lead_pos.y = clampf(lead_pos.y, COURT_TOP + 10.0, COURT_BOTTOM - 10.0)
	var to_t: Vector2 = lead_pos - ground_pos
	var dist: float   = to_t.length()
	if dist < 38.0:
		var receiver := pass_target
		pickup(pass_target)
		pass_target = null
		emit_signal("ball_caught", receiver)
		return
	direction  = to_t.normalized()
	ground_pos += direction * PASS_SPEED * delta
	z_height    = 20.0 + sin(clampf(1.0 - dist / 400.0, 0.0, 1.0) * PI) * 42.0

func _simulate_loose(delta: float) -> void:
	z_vel    -= GRAVITY * delta
	z_height  = maxf(0.0, z_height + z_vel * delta)
	if z_height <= 0.0:
		if absf(z_vel) > 35.0:
			z_vel = -z_vel * BOUNCE_DAMPEN
		else:
			z_vel = 0.0
	direction  = direction.move_toward(Vector2.ZERO, 130.0 * delta)
	ground_pos += direction * 85.0 * delta
	if ground_pos.x <= COURT_LEFT or ground_pos.x >= COURT_RIGHT:
		direction.x = -direction.x
	if ground_pos.y <= COURT_TOP or ground_pos.y >= COURT_BOTTOM:
		direction.y = -direction.y
	ground_pos.x = clampf(ground_pos.x, COURT_LEFT, COURT_RIGHT)
	ground_pos.y = clampf(ground_pos.y, COURT_TOP, COURT_BOTTOM)

func _simulate_scoring(delta: float) -> void:
	# Ball drops through the net visually before the signal fires
	_scoring_timer -= delta
	z_vel   -= GRAVITY * 0.6 * delta   # softer gravity for cinematic drop
	z_height += z_vel * delta
	# Stay locked to rim center X/Y so it drops straight through
	ground_pos = ground_pos.lerp(target_rim, 0.35)
	if _scoring_timer <= 0.0:
		ball_state = BallState.DEAD
		emit_signal("basket_scored", _scoring_team, _scoring_pts, _scoring_is_dunk, last_shooter)

# ── Helpers ───────────────────────────────────────────────────────────────────

func _on_rim_hit() -> void:
	rim_bounces += 1

	if _will_score:
		if rim_bounces == 1:
			# 50% swish (no bounce), 50% one-rattle-then-in
			if randf() < 0.55:
				_begin_scoring(false)
				return
			# Rattle: very short bounce before dropping in
			z_vel     = absf(z_vel) * 0.25 + 30.0
			var rattle_angle: float = randf_range(-0.5, 0.5)
			direction = Vector2(direction.x * cos(rattle_angle) - direction.y * sin(rattle_angle),
				direction.x * sin(rattle_angle) + direction.y * cos(rattle_angle)).normalized() * 0.4
			return
		# After rattle: score
		_begin_scoring(false)
		return

	# Miss path — emit miss signal on first hit
	if not _miss_emitted:
		_emit_miss_if_needed()

	# Realistic miss bounce: angle off the rim based on approach angle
	var rim_to_ball: Vector2 = (ground_pos - target_rim).normalized()
	if rim_to_ball.length() < 0.01:
		rim_to_ball = direction * -1.0
	var bounce_dir: Vector2 = rim_to_ball + Vector2(randf_range(-0.5, 0.5), randf_range(-0.3, 0.3))
	var to_paint: Vector2 = (Vector2(480.0, 275.0) - ground_pos).normalized() * 0.25
	bounce_dir = (bounce_dir + to_paint).normalized()
	direction  = bounce_dir
	z_vel = absf(z_vel) * BOUNCE_DAMPEN + randf_range(40.0, 80.0)
	_to_loose()  # I-02: immediately available for rebound pickup

func _begin_scoring(is_dunk: bool) -> void:
	_scoring_team    = 0 if target_rim.x > 480.0 else 1
	_scoring_pts     = 2 if is_dunk else (3 if _shot_dist > THREE_POINT_DIST else 2)  # I-08: dunks always 2pts
	_scoring_is_dunk = is_dunk
	_scoring_timer   = SCORING_DURATION
	ball_state       = BallState.SCORING
	# Center on rim for the drop-through
	ground_pos = target_rim
	z_height   = RIM_HEIGHT + 5.0
	z_vel      = -120.0
	direction  = Vector2.ZERO

func _check_backboard() -> bool:
	var on_left_side := target_rim.x < 480.0
	var board_x: float = BOARD_LEFT if on_left_side else BOARD_RIGHT
	var past_board: bool = (on_left_side and ground_pos.x <= board_x) or \
		(not on_left_side and ground_pos.x >= board_x)
	if past_board and absf(ground_pos.y - target_rim.y) < BOARD_Y_RANGE and z_height > 0.0:
		direction.x = -direction.x * 0.72
		ground_pos.x = board_x + (1.0 if on_left_side else -1.0)
		z_vel = z_vel * 0.80
		return true
	return false

func _to_loose() -> void:
	# I-05: clear OOP cutter flag so they don't sprint the rim forever
	if pass_target != null and pass_target.is_oop_cutting:
		pass_target.is_oop_cutting = false
	pass_target  = null
	ball_state   = BallState.LOOSE
	z_height     = maxf(0.0, z_height)
	if z_height == 0.0:
		z_vel = 0.0
	ground_pos.x = clampf(ground_pos.x, COURT_LEFT, COURT_RIGHT)
	ground_pos.y = clampf(ground_pos.y, COURT_TOP, COURT_BOTTOM)

func _emit_miss_if_needed() -> void:
	if not _miss_emitted and last_shooter != null:
		emit_signal("basket_missed_shot", last_shooter)
		_miss_emitted = true

func _out_of_court() -> bool:
	return ground_pos.x < COURT_LEFT or ground_pos.x > COURT_RIGHT or \
		ground_pos.y < COURT_TOP or ground_pos.y > COURT_BOTTOM
