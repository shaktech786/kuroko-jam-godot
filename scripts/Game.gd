extends Node2D

const RIM_LEFT  := Vector2(100.0, 275.0)
const RIM_RIGHT := Vector2(860.0, 275.0)

const COURT_NEAR_Y: float = 440.0
const COURT_FAR_Y:  float = 110.0
const PERSP_FAR_X:  float = 0.865
const DEPTH_NEAR:   float = 1.15
const DEPTH_FAR:    float = 0.60

var _players: Array[Player] = []
var _ball: Ball = null

@onready var _score_label: Label = $HUD/ScoreLabel
@onready var _clock_label: Label = $HUD/ClockLabel
@onready var _camera: Camera2D = $Camera2D

var _shake_timer: float = 0.0
var _shake_strength: float = 0.0

func _ready() -> void:
	GameManager.score_updated.connect(_on_score_updated)
	GameManager.state_changed.connect(_on_state_changed)
	GameManager.change_state(GameManager.GameState.PLAYING)
	_spawn_entities()

func _process(delta: float) -> void:
	queue_redraw()
	_update_clock_label()
	_update_shake(delta)
	_check_ball_pickup()

func _update_shake(delta: float) -> void:
	if _shake_timer > 0.0:
		_shake_timer -= delta
		_camera.offset = Vector2(
			randf_range(-_shake_strength, _shake_strength),
			randf_range(-_shake_strength, _shake_strength))
	else:
		_camera.offset = Vector2.ZERO

func _update_clock_label() -> void:
	if not _clock_label:
		return
	var secs: int = int(GameManager.game_clock)
	_clock_label.text = "%d:%02d" % [secs / 60, secs % 60]

# ── Perspective ────────────────────────────────────────────────────────────────

func _pt(y: float) -> float:
	return clamp((y - COURT_FAR_Y) / (COURT_NEAR_Y - COURT_FAR_Y), 0.0, 1.0)

func _px(wx: float, wy: float) -> float:
	return 480.0 + (wx - 480.0) * lerp(PERSP_FAR_X, 1.0, _pt(wy))

func _ds(wy: float) -> float:
	return lerp(DEPTH_FAR, DEPTH_NEAR, _pt(wy))

func _pline(x0: float, y0: float, x1: float, y1: float, col: Color, w: float = 2.0) -> void:
	draw_line(Vector2(_px(x0, y0), y0), Vector2(_px(x1, y1), y1), col, w)

func _parc(cx: float, cy: float, r: float, a0: float, a1: float, steps: int, col: Color, w: float = 2.0) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i in steps + 1:
		var t: float = float(i) / float(steps)
		var angle: float = a0 + (a1 - a0) * t
		var wx: float = cx + cos(angle) * r
		var wy: float = cy + sin(angle) * r
		pts.append(Vector2(_px(wx, wy), wy))
	draw_polyline(pts, col, w)

# ── Draw ───────────────────────────────────────────────────────────────────────

func _draw() -> void:
	_draw_court()
	for p in _players:
		_draw_shadow_at(p.position, p.z_height, 18.0, 7.0)
	if _ball:
		_draw_shadow_at(_ball.ground_pos, _ball.z_height, 10.0, 4.0)
	var sorted: Array[Player] = _players.duplicate()
	sorted.sort_custom(func(a: Player, b: Player) -> bool: return a.position.y < b.position.y)
	for p in sorted:
		_draw_player(p)
	if _ball:
		_draw_ball(_ball)

func _draw_court() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color(0.07, 0.07, 0.11))
	draw_rect(Rect2(0, 0, 960, COURT_FAR_Y), Color(0.12, 0.12, 0.18))
	draw_rect(Rect2(0, COURT_NEAR_Y, 960, 540.0 - COURT_NEAR_Y), Color(0.12, 0.12, 0.18))

	# Floor trapezoid (darker at far end = depth lighting)
	var fl: PackedVector2Array = PackedVector2Array([
		Vector2(_px(20.0, COURT_NEAR_Y), COURT_NEAR_Y),
		Vector2(_px(940.0, COURT_NEAR_Y), COURT_NEAR_Y),
		Vector2(_px(940.0, COURT_FAR_Y), COURT_FAR_Y),
		Vector2(_px(20.0, COURT_FAR_Y), COURT_FAR_Y),
	])
	var cn: Color = Color(0.72, 0.48, 0.18)
	var cf: Color = Color(0.48, 0.32, 0.11)
	draw_polygon(fl, PackedColorArray([cn, cn, cf, cf]))

	# Wood grain
	for i in 10:
		var wy: float = COURT_FAR_Y + (COURT_NEAR_Y - COURT_FAR_Y) * (float(i) + 0.5) / 10.0
		_pline(20.0, wy, 940.0, wy, Color(0.55, 0.37, 0.12, 0.35), 1.0)

	var lc: Color = Color(1.0, 1.0, 1.0, 0.55)

	# Paint fill (perspective quads)
	var py0: float = COURT_FAR_Y + (COURT_NEAR_Y - COURT_FAR_Y) * 0.22
	var py1: float = COURT_FAR_Y + (COURT_NEAR_Y - COURT_FAR_Y) * 0.78
	var pc_l: Color = Color(0.35, 0.18, 0.60, 0.28)
	var pc_r: Color = Color(0.60, 0.15, 0.15, 0.28)
	draw_polygon(PackedVector2Array([
		Vector2(_px(20.0, py1), py1), Vector2(_px(190.0, py1), py1),
		Vector2(_px(190.0, py0), py0), Vector2(_px(20.0, py0), py0)]),
		PackedColorArray([pc_l, pc_l, pc_l, pc_l]))
	draw_polygon(PackedVector2Array([
		Vector2(_px(770.0, py1), py1), Vector2(_px(940.0, py1), py1),
		Vector2(_px(940.0, py0), py0), Vector2(_px(770.0, py0), py0)]),
		PackedColorArray([pc_r, pc_r, pc_r, pc_r]))

	# Paint lines
	_pline(190.0, py0, 190.0, py1, lc); _pline(770.0, py0, 770.0, py1, lc)
	_pline(20.0, py0, 190.0, py0, lc); _pline(20.0, py1, 190.0, py1, lc)
	_pline(770.0, py0, 940.0, py0, lc); _pline(770.0, py1, 940.0, py1, lc)

	# Free throw circles, center features
	_parc(190.0, 275.0, 60.0, 0.0, TAU, 32, lc)
	_parc(770.0, 275.0, 60.0, 0.0, TAU, 32, lc)
	_pline(480.0, COURT_FAR_Y, 480.0, COURT_NEAR_Y, lc)
	_parc(480.0, 275.0, 60.0, 0.0, TAU, 32, lc)

	# 3-point arcs: LEFT opens right (toward center), RIGHT opens left (toward center)
	_parc(RIM_LEFT.x,  RIM_LEFT.y,  180.0, -PI * 0.5,  PI * 0.5,  32, lc)
	_parc(RIM_RIGHT.x, RIM_RIGHT.y, 180.0,  PI * 0.5,  PI * 1.5,  32, lc)

	# Court boundary
	_pline(20.0, COURT_FAR_Y, 940.0, COURT_FAR_Y, lc)
	_pline(20.0, COURT_NEAR_Y, 940.0, COURT_NEAR_Y, lc)
	_pline(20.0, COURT_FAR_Y, 20.0, COURT_NEAR_Y, lc)
	_pline(940.0, COURT_FAR_Y, 940.0, COURT_NEAR_Y, lc)

	# Backboards + poles + rims
	_pline(16.0, 245.0, 16.0, 305.0, Color(0.85, 0.93, 1.0), 5.0)
	_pline(944.0, 245.0, 944.0, 305.0, Color(0.85, 0.93, 1.0), 5.0)
	_pline(16.0, 275.0, 52.0, 275.0, Color(0.55, 0.55, 0.55), 3.0)
	_pline(944.0, 275.0, 908.0, 275.0, Color(0.55, 0.55, 0.55), 3.0)
	var rs: float = _ds(275.0) * 14.0
	var rl: Vector2 = Vector2(_px(RIM_LEFT.x, RIM_LEFT.y), RIM_LEFT.y)
	var rr: Vector2 = Vector2(_px(RIM_RIGHT.x, RIM_RIGHT.y), RIM_RIGHT.y)
	draw_circle(rl, rs, Color(1.0, 0.45, 0.0))
	draw_arc(rl, rs, 0.0, TAU, 20, Color(0.7, 0.3, 0.0), 3.0)
	draw_circle(rr, rs, Color(1.0, 0.45, 0.0))
	draw_arc(rr, rs, 0.0, TAU, 20, Color(0.7, 0.3, 0.0), 3.0)

func _draw_shadow_at(ground: Vector2, z: float, rx: float, ry: float) -> void:
	var s: float = _ds(ground.y)
	var t: float = clamp(1.0 - z / 220.0, 0.05, 1.0)
	draw_set_transform(Vector2(_px(ground.x, ground.y), ground.y + 4.0 * s), 0.0, Vector2(rx * s * t, ry * s * t))
	draw_circle(Vector2.ZERO, 1.0, Color(0.0, 0.0, 0.0, 0.30 * t))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_player(p: Player) -> void:
	var s: float = _ds(p.position.y)
	var sx: float = _px(p.position.x, p.position.y)
	var dp: Vector2 = Vector2(sx, p.position.y - p.z_height * s)
	var col: Color = Color(0.18, 0.45, 0.90) if p.team == 0 else Color(0.90, 0.18, 0.18)
	if p.is_active:
		col = col.lightened(0.18)
	draw_rect(Rect2(dp + Vector2(-10.0 * s, -24.0 * s), Vector2(20.0 * s, 30.0 * s)), col)
	draw_circle(dp + Vector2(0.0, -30.0 * s), 8.0 * s, col.lightened(0.1))
	if p.is_active:
		draw_circle(Vector2(sx, p.position.y + 8.0 * s), 4.0 * s, Color(1, 1, 0, 0.85))
	if p.on_fire:
		draw_arc(dp + Vector2(0.0, -15.0 * s), 16.0 * s, 0.0, TAU, 16, Color(1.0, 0.5, 0.0), 3.0)
	var bar_col: Color = Color(0.2, 0.8, 1.0) if p.turbo_state != Player.TurboState.COOLDOWN else Color(0.5, 0.5, 0.5)
	draw_rect(Rect2(dp + Vector2(-10.0 * s, 10.0 * s), Vector2(20.0 * s * p.turbo_meter, 3.0 * s)), bar_col)

func _draw_ball(b: Ball) -> void:
	var s: float = _ds(b.ground_pos.y)
	var dp: Vector2 = Vector2(_px(b.ground_pos.x, b.ground_pos.y), b.ground_pos.y - b.z_height * s)
	draw_circle(dp, 10.0 * s, Color(1.0, 0.42, 0.08))
	draw_arc(dp, 10.0 * s, 0.0, TAU, 12, Color(0.5, 0.2, 0.0, 0.6), 1.5)

# ── Entities ───────────────────────────────────────────────────────────────────

func _spawn_entities() -> void:
	var ball_scn: PackedScene = load("res://scenes/Ball.tscn")
	_ball = ball_scn.instantiate() as Ball
	add_child(_ball)
	_ball.ground_pos = Vector2(480, 275)
	_ball.basket_scored.connect(_on_basket_scored)

	var player_scn: PackedScene = load("res://scenes/Player.tscn")

	var p1: Player = player_scn.instantiate() as Player
	add_child(p1)
	p1.position = Vector2(350, 275)
	p1.setup({"speed": 8, "shoot": 7, "dunk": 10, "block": 8, "steal": 5}, 0, 0)
	p1.is_human_controlled = true
	p1.is_active = true
	_players.append(p1)
	_ball.pickup(p1)

	var p2: Player = player_scn.instantiate() as Player
	add_child(p2)
	p2.position = Vector2(310, 320)
	p2.setup({"speed": 8, "shoot": 5, "dunk": 3, "block": 4, "steal": 10}, 0, 1)
	_players.append(p2)

	for i in 2:
		var pe: Player = player_scn.instantiate() as Player
		add_child(pe)
		pe.position = Vector2(620 + i * 40, 270 + i * 30)
		pe.setup({"speed": 7, "shoot": 8, "dunk": 6, "block": 5, "steal": 5}, 1, i)
		_players.append(pe)

func _check_ball_pickup() -> void:
	if not _ball or _ball.ball_state != Ball.BallState.LOOSE:
		return
	for p in _players:
		if p.position.distance_to(_ball.ground_pos) < 40.0 and _ball.z_height < 45.0:
			_ball.pickup(p)
			return

# ── Signals ────────────────────────────────────────────────────────────────────

func _on_basket_scored(team: int, points: int) -> void:
	GameManager.basket_made(team, points)
	_shake_timer = 0.4
	_shake_strength = 6.0
	await get_tree().create_timer(1.2).timeout
	_ball.ground_pos = Vector2(480, 275)
	_ball.z_height = 0.0
	_ball.z_vel = 0.0
	_ball.direction = Vector2.ZERO
	_ball.ball_state = Ball.BallState.LOOSE
	GameManager.set_possession(1 - team)
	GameManager.change_state(GameManager.GameState.PLAYING)

func _on_score_updated(home: int, away: int) -> void:
	if _score_label:
		_score_label.text = "%d  -  %d" % [home, away]

func _on_state_changed(_new_state: GameManager.GameState) -> void:
	pass

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("action_shoot"):
		var ap: Player = _get_active_player()
		if not ap or not ap.has_ball:
			return
		var rim: Vector2 = RIM_RIGHT if ap.team == 0 else RIM_LEFT
		_ball.shoot(ap.position, ap.z_height + 20.0, rim)

func _get_active_player() -> Player:
	for p in _players:
		if p.is_active and p.is_human_controlled:
			return p
	return null
