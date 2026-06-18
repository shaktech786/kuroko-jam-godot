extends Node2D

const RIM_LEFT  := Vector2(100.0, 275.0)
const RIM_RIGHT := Vector2(860.0, 275.0)
const DUNK_RANGE := 95.0

const COURT_NEAR_Y: float = 440.0
const COURT_FAR_Y:  float = 110.0
const PERSP_FAR_X:  float = 0.865
const DEPTH_NEAR:   float = 1.15
const DEPTH_FAR:    float = 0.60

# Team colors
const COLOR_TEAM0       := Color(0.15, 0.35, 0.85)   # Seirin blue
const COLOR_TEAM1       := Color(0.85, 0.15, 0.15)   # Touou red
const COLOR_TEAM0_LIGHT := Color(0.45, 0.65, 1.0)
const COLOR_TEAM1_LIGHT := Color(1.0,  0.45, 0.45)
const COLOR_SKIN        := Color(0.94, 0.76, 0.58)
const COLOR_SHOE0       := Color(0.95, 0.95, 0.95)   # white Nikes
const COLOR_SHOE1       := Color(0.10, 0.10, 0.10)   # black shoes

var _players: Array[Player] = []
var _ball: Ball = null

@onready var _announce_label: Label = $HUD/AnnouncerLabel
@onready var _camera: Camera2D      = $Camera2D

# Sprite sheets — loaded once, two teams
var _sheet: Array[Texture2D] = [null, null]
const FRAME_W := 48
const FRAME_H := 64
# Frame indices on the sheet
const FR_IDLE       := 0
const FR_RUN_A      := 1
const FR_RUN_B      := 2
const FR_JUMP       := 3
const FR_SHOOT      := 4
const FR_DUNK       := 5
const FR_KNOCKDOWN  := 6
const FR_ON_FIRE    := 7

var _shake_timer: float    = 0.0
var _shake_strength: float = 0.0
var _announce_tween: Tween = null

var _flash_color: Color = Color.TRANSPARENT
var _flash_timer: float = 0.0

var _walk_t: float = 0.0   # global walk cycle timer

# Crowd reaction
var _crowd_pop: float  = 0.0

# Turbo trail per player: ring buffer of recent positions
var _turbo_trails: Array = []   # Array of Array[Vector2]

# Used for announcement dedup (no consecutive repeats)
var _last_announce: String = ""

# Score popups
class ScorePopup:
	var text:  String  = ""
	var pos:   Vector2 = Vector2.ZERO
	var life:  float   = 0.0
	var color: Color   = Color.WHITE

var _popups: Array = []

# Overlay
var _overlay_text:  String = ""
var _overlay_sub:   String = ""
var _overlay_alpha: float  = 0.0
var _overlay_tween: Tween  = null

# ── Ready ─────────────────────────────────────────────────────────────────────

func _ready() -> void:
	GameManager.score_updated.connect(_on_score_updated)
	GameManager.state_changed.connect(_on_state_changed)
	GameManager.fire_changed.connect(_on_fire_changed)
	GameManager.shot_clock_violated.connect(_on_shot_clock_violated)

	# Load sprite sheets (silent fallback to procedural if missing)
	var sheet0 := "res://assets/sprites/player_team0.png"
	var sheet1 := "res://assets/sprites/player_team1.png"
	if ResourceLoader.exists(sheet0):
		_sheet[0] = load(sheet0)
	if ResourceLoader.exists(sheet1):
		_sheet[1] = load(sheet1)

	GameManager.reset_game()
	_spawn_entities()
	_begin_tipoff()

func _process(delta: float) -> void:
	_walk_t += delta * 7.0
	queue_redraw()
	_update_shake(delta)
	_update_flash(delta)
	_update_popups(delta)
	_crowd_pop = maxf(0.0, _crowd_pop - delta * 2.5)
	_update_turbo_trails()

	if GameManager.state == GameManager.GameState.PLAYING:
		_check_ball_pickup()
		_check_pass_interception()
		_check_oop_catch()
		_check_dunk_complete()
		_check_block_attempt()

func _update_turbo_trails() -> void:
	while _turbo_trails.size() < _players.size():
		_turbo_trails.append([])
	for i in _players.size():
		var p := _players[i]
		var trail: Array = _turbo_trails[i]
		if p.turbo_state == Player.TurboState.TURBO and p.velocity.length() > 20.0:
			trail.append(p.position)
			if trail.size() > 6:
				trail.pop_front()
		else:
			if trail.size() > 0:
				trail.pop_front()

func _update_shake(delta: float) -> void:
	if _shake_timer > 0.0:
		_shake_timer -= delta
		_camera.offset = Vector2(randf_range(-_shake_strength, _shake_strength),
			randf_range(-_shake_strength, _shake_strength))
	else:
		_camera.offset = Vector2.ZERO

func _update_flash(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		_flash_color.a = clampf(_flash_timer * 3.0, 0.0, 0.45)
	else:
		_flash_color.a = 0.0

func _update_popups(delta: float) -> void:
	var i := 0
	while i < _popups.size():
		var pop: ScorePopup = _popups[i] as ScorePopup
		pop.life  -= delta
		pop.pos.y -= 55.0 * delta
		if pop.life <= 0.0:
			_popups.remove_at(i)
		else:
			i += 1

func _spawn_popup(text: String, pos: Vector2, col: Color) -> void:
	var p := ScorePopup.new()
	p.text  = text
	p.pos   = pos
	p.life  = 1.8
	p.color = col
	_popups.append(p)

# ── Perspective ───────────────────────────────────────────────────────────────

func _pt(y: float) -> float:
	return clamp((y - COURT_FAR_Y) / (COURT_NEAR_Y - COURT_FAR_Y), 0.0, 1.0)

func _px(wx: float, wy: float) -> float:
	return 480.0 + (wx - 480.0) * lerpf(PERSP_FAR_X, 1.0, _pt(wy))

func _ds(wy: float) -> float:
	return lerpf(DEPTH_FAR, DEPTH_NEAR, _pt(wy))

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

# ── Draw ──────────────────────────────────────────────────────────────────────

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
	_draw_popups()
	_draw_hud()
	if _flash_color.a > 0.01:
		draw_rect(Rect2(0, 0, 960, 540), _flash_color)
	if _overlay_alpha > 0.01:
		_draw_overlay()

# ── Court ─────────────────────────────────────────────────────────────────────

func _draw_court() -> void:
	# Background walls/ceiling
	draw_rect(Rect2(0, 0, 960, 540), Color(0.06, 0.06, 0.10))
	draw_rect(Rect2(0, 0, 960, COURT_FAR_Y),   Color(0.10, 0.10, 0.16))
	draw_rect(Rect2(0, COURT_NEAR_Y, 960, 540.0 - COURT_NEAR_Y), Color(0.10, 0.10, 0.16))

	# Crowd silhouettes in background
	_draw_crowd()

	# Floor — perspective wood gradient
	var fl: PackedVector2Array = PackedVector2Array([
		Vector2(_px(20.0, COURT_NEAR_Y), COURT_NEAR_Y),
		Vector2(_px(940.0, COURT_NEAR_Y), COURT_NEAR_Y),
		Vector2(_px(940.0, COURT_FAR_Y), COURT_FAR_Y),
		Vector2(_px(20.0, COURT_FAR_Y), COURT_FAR_Y),
	])
	var cn: Color = Color(0.76, 0.52, 0.20)
	var cf: Color = Color(0.52, 0.34, 0.12)
	draw_polygon(fl, PackedColorArray([cn, cn, cf, cf]))

	# Floorboard lines
	for i in 14:
		var wy: float = COURT_FAR_Y + (COURT_NEAR_Y - COURT_FAR_Y) * (float(i) + 0.5) / 14.0
		_pline(20.0, wy, 940.0, wy, Color(0.55, 0.37, 0.12, 0.22), 1.0)

	# Court markings
	var lc: Color  = Color(1.0, 1.0, 1.0, 0.65)
	var py0: float = COURT_FAR_Y  + (COURT_NEAR_Y - COURT_FAR_Y) * 0.22
	var py1: float = COURT_NEAR_Y - (COURT_NEAR_Y - COURT_FAR_Y) * 0.22

	# Paint zones
	var pc_l: Color = Color(0.35, 0.18, 0.62, 0.32)
	var pc_r: Color = Color(0.62, 0.15, 0.15, 0.32)
	draw_polygon(PackedVector2Array([
		Vector2(_px(20.0, py1), py1), Vector2(_px(190.0, py1), py1),
		Vector2(_px(190.0, py0), py0), Vector2(_px(20.0, py0), py0)]),
		PackedColorArray([pc_l, pc_l, pc_l, pc_l]))
	draw_polygon(PackedVector2Array([
		Vector2(_px(770.0, py1), py1), Vector2(_px(940.0, py1), py1),
		Vector2(_px(940.0, py0), py0), Vector2(_px(770.0, py0), py0)]),
		PackedColorArray([pc_r, pc_r, pc_r, pc_r]))

	_pline(190.0, py0, 190.0, py1, lc); _pline(770.0, py0, 770.0, py1, lc)
	_pline(20.0,  py0, 190.0, py0, lc); _pline(20.0,  py1, 190.0, py1, lc)
	_pline(770.0, py0, 940.0, py0, lc); _pline(770.0, py1, 940.0, py1, lc)

	_parc(190.0, 275.0, 60.0, 0.0, TAU, 32, lc)
	_parc(770.0, 275.0, 60.0, 0.0, TAU, 32, lc)
	_pline(480.0, COURT_FAR_Y, 480.0, COURT_NEAR_Y, lc)
	_parc(480.0, 275.0, 60.0, 0.0, TAU, 32, lc)

	# 3-point arcs
	_parc(RIM_LEFT.x,  RIM_LEFT.y,  185.0, -PI * 0.48, PI * 0.48,  32, lc)
	_parc(RIM_RIGHT.x, RIM_RIGHT.y, 185.0,  PI * 0.52, PI * 1.48,  32, lc)

	# Court boundary
	_pline(20.0, COURT_FAR_Y,   940.0, COURT_FAR_Y,   lc)
	_pline(20.0, COURT_NEAR_Y,  940.0, COURT_NEAR_Y,  lc)
	_pline(20.0, COURT_FAR_Y,   20.0,  COURT_NEAR_Y,  lc)
	_pline(940.0, COURT_FAR_Y,  940.0, COURT_NEAR_Y,  lc)

	# Backboards
	_pline(16.0, 245.0,  16.0, 305.0,  Color(0.88, 0.95, 1.0), 6.0)
	_pline(944.0, 245.0, 944.0, 305.0, Color(0.88, 0.95, 1.0), 6.0)
	_pline(16.0, 275.0,  55.0, 275.0,  Color(0.6, 0.6, 0.6),   3.0)
	_pline(944.0, 275.0, 905.0, 275.0, Color(0.6, 0.6, 0.6),   3.0)

	# Rims + nets
	var rs: float  = _ds(275.0) * 14.0
	var rl: Vector2 = Vector2(_px(RIM_LEFT.x, RIM_LEFT.y), RIM_LEFT.y)
	var rr: Vector2 = Vector2(_px(RIM_RIGHT.x, RIM_RIGHT.y), RIM_RIGHT.y)
	_draw_net(rl, rs)
	draw_circle(rl, rs, Color(1.0, 0.42, 0.0, 0.95))
	draw_arc(rl, rs, 0.0, TAU, 24, Color(0.65, 0.28, 0.0), 3.5)
	_draw_net(rr, rs)
	draw_circle(rr, rs, Color(1.0, 0.42, 0.0, 0.95))
	draw_arc(rr, rs, 0.0, TAU, 24, Color(0.65, 0.28, 0.0), 3.5)

func _draw_crowd() -> void:
	var base_col  := Color(0.14, 0.14, 0.22, 0.9)
	var hi_col    := Color(0.20, 0.20, 0.32, 0.8)
	var pop_lift: float = _crowd_pop * 12.0
	var pop_bright: float = _crowd_pop * 0.25
	for i in 28:
		var x: float    = 20.0 + float(i) * 34.0
		var h: float    = 18.0 + float((i * 7 + 3) % 9) * 3.0
		var y_base: float = COURT_FAR_Y - 2.0 - pop_lift * (0.6 + 0.4 * sin(float(i) * 0.7))
		var col: Color  = hi_col if i % 3 == 0 else base_col
		col = col.lightened(pop_bright)
		draw_rect(Rect2(x, y_base - h, 28.0, h), col)
		draw_circle(Vector2(x + 14.0, y_base - h - 8.0), 9.0, col)

func _draw_net(center: Vector2, rim_r: float) -> void:
	var net_col := Color(0.92, 0.92, 0.92, 0.80)
	var net_h   := rim_r * 1.8
	var top_y   := center.y + rim_r * 0.25
	var bot_y   := top_y + net_h
	var segs    := 7
	for i in segs + 1:
		var t:     float = float(i) / float(segs)
		var top_x: float = center.x - rim_r + rim_r * 2.0 * t
		var bot_x: float = lerpf(top_x, center.x, 0.30)
		draw_line(Vector2(top_x, top_y), Vector2(bot_x, bot_y), net_col, 1.0)
	for i in 3:
		var ht:  float = float(i + 1) / 4.0
		var hw:  float = rim_r * (1.0 - ht * 0.30)
		var hy:  float = top_y + net_h * ht
		draw_line(Vector2(center.x - hw, hy), Vector2(center.x + hw, hy), net_col, 1.0)

func _draw_shadow_at(ground: Vector2, z: float, rx: float, ry: float) -> void:
	var s: float = _ds(ground.y)
	var t: float = clamp(1.0 - z / 220.0, 0.05, 1.0)
	draw_set_transform(Vector2(_px(ground.x, ground.y), ground.y + 4.0 * s), 0.0, Vector2(rx * s * t, ry * s * t))
	draw_circle(Vector2.ZERO, 1.0, Color(0.0, 0.0, 0.0, 0.35 * t))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# ── Player drawing ────────────────────────────────────────────────────────────

func _draw_player(p: Player) -> void:
	var s: float      = _ds(p.position.y)
	var sx: float     = _px(p.position.x, p.position.y)
	var base: Vector2 = Vector2(sx, p.position.y - p.z_height * s)
	var flip_left: bool = p.face_dir.x < 0.0

	# Turbo speed trail
	var pidx := _players.find(p)
	if pidx >= 0 and pidx < _turbo_trails.size():
		var trail: Array = _turbo_trails[pidx]
		for ti in trail.size():
			var t_frac: float = float(ti) / float(trail.size())
			var tp: Vector2 = Vector2(_px((trail[ti] as Vector2).x, (trail[ti] as Vector2).y), (trail[ti] as Vector2).y)
			var ts: float = _ds((trail[ti] as Vector2).y)
			draw_circle(tp, 8.0 * ts * t_frac, Color(0.3, 0.75, 1.0, 0.35 * t_frac))

	# On-fire glow rings (behind sprite)
	if p.on_fire:
		for ring in 3:
			var ring_r: float     = (24.0 + float(ring) * 9.0) * s
			var ring_alpha: float = 0.65 - float(ring) * 0.18
			var ring_col: Color
			if ring == 0:   ring_col = Color(1.0, 0.30, 0.0, ring_alpha)
			elif ring == 1: ring_col = Color(1.0, 0.60, 0.0, ring_alpha * 0.7)
			else:           ring_col = Color(1.0, 0.92, 0.1, ring_alpha * 0.4)
			draw_arc(base + Vector2(0.0, -24.0 * s), ring_r, 0.0, TAU, 20, ring_col, 3.0 - float(ring) * 0.7)
	elif p.consecutive_makes == 2:
		draw_arc(base + Vector2(0.0, -24.0 * s), 20.0 * s, 0.0, TAU, 14, Color(1.0, 0.78, 0.0, 0.65), 2.0)

	# Stun stars
	if p.stun_timer > 0.5:
		for i in 3:
			var angle: float = _walk_t * 3.0 + float(i) * TAU / 3.0
			var star_pos: Vector2 = base + Vector2(cos(angle), sin(angle) - 1.0) * 14.0 * s
			draw_circle(star_pos, 3.5 * s, Color(1.0, 1.0, 0.0, 0.9))

	# ── Sprite or procedural body ──────────────────────────────────────────────
	var sheet := _sheet[p.team]
	if sheet != null:
		_draw_player_sprite(p, base, s, flip_left, sheet)
	else:
		_draw_player_procedural(p, base, s, flip_left)

	# Active indicator (ground ring)
	if p.is_active and not p.is_knocked_down:
		draw_arc(Vector2(sx, p.position.y + 2.0), 9.0 * s, 0.0, TAU, 8,
			Color(1.0, 1.0, 0.0, 0.9), 2.2 * s)

	# Call-for-pass indicator (pulsing "PASS!" above player)
	if p.pass_requested and not p.has_ball:
		var pulse: float = 0.65 + 0.35 * sin(_walk_t * 6.0)
		draw_string(ThemeDB.fallback_font, base + Vector2(0.0, -88.0 * s), "PASS!",
			HORIZONTAL_ALIGNMENT_CENTER, -1, int(11.0 * s),
			Color(0.2, 1.0, 0.2, pulse))

	# Turbo bar
	var bar_w: float = 26.0 * s
	var bar_h: float = 3.5 * s
	var bar_bg := Rect2(base + Vector2(-bar_w * 0.5, 16.0 * s), Vector2(bar_w, bar_h))
	draw_rect(bar_bg, Color(0, 0, 0, 0.55))
	var bar_col: Color = Color(1.0, 0.45, 0.0) if p.on_fire \
		else (Color(0.5, 0.5, 0.5) if p.turbo_state == Player.TurboState.COOLDOWN \
		else Color(0.15, 0.85, 1.0))
	draw_rect(Rect2(bar_bg.position, Vector2(bar_w * p.turbo_meter, bar_h)), bar_col)

	# Name tag
	draw_string(ThemeDB.fallback_font, base + Vector2(0.0, -72.0 * s), p.char_name,
		HORIZONTAL_ALIGNMENT_CENTER, -1, int(9.0 * s), Color(1.0, 1.0, 1.0, 0.85))

func _draw_player_sprite(p: Player, base: Vector2, s: float, flip_left: bool, sheet: Texture2D) -> void:
	# Pick frame
	var frame := FR_IDLE
	if p.is_knocked_down:
		frame = FR_KNOCKDOWN
	elif p.is_dunking:
		frame = FR_DUNK
	elif p.is_jumping and p.z_height > 15.0:
		frame = FR_JUMP
	elif p.on_fire and not p.has_ball:
		frame = FR_ON_FIRE
	elif p.has_ball and not p.is_ai:
		frame = FR_SHOOT  # holding ball = show shoot-ready pose
	else:
		# Run cycle: alternate frames based on walk timer per-player
		var walk_phase: float = _walk_t + float(p.player_index) * 1.3
		var is_moving: bool = p.velocity.length() > 10.0
		if is_moving:
			frame = FR_RUN_A if int(walk_phase) % 2 == 0 else FR_RUN_B

	var src_rect := Rect2(float(frame * FRAME_W), 0.0, float(FRAME_W), float(FRAME_H))
	var dw: float = float(FRAME_W) * s * 1.4
	var dh: float = float(FRAME_H) * s * 1.4
	var modulate := Color(0.75, 0.75, 0.85) if p.stun_timer > 0.0 else Color.WHITE

	var dest_rect: Rect2
	if flip_left:
		dest_rect = Rect2(base.x + dw * 0.5, base.y - dh, -dw, dh)
	else:
		dest_rect = Rect2(base.x - dw * 0.5, base.y - dh, dw, dh)

	draw_texture_rect_region(sheet, dest_rect, src_rect, modulate)

func _draw_player_procedural(p: Player, base: Vector2, s: float, flip_left: bool) -> void:
	var jersey_col: Color = COLOR_TEAM0 if p.team == 0 else COLOR_TEAM1
	var jersey_hi:  Color = COLOR_TEAM0_LIGHT if p.team == 0 else COLOR_TEAM1_LIGHT
	var shoe_col:   Color = COLOR_SHOE0 if p.team == 0 else COLOR_SHOE1
	var flip: float = -1.0 if flip_left else 1.0
	if p.is_knocked_down:
		_draw_player_knockdown(base, s, flip, jersey_col, shoe_col)
		return
	var walk_offset: float = float(p.player_index) * 1.1
	var is_moving: bool = p.velocity.length() > 10.0
	var leg_swing: float = sin(_walk_t + walk_offset) * 10.0 * s if is_moving else 0.0
	var arm_swing: float = -leg_swing * 0.6
	if p.is_jumping or p.is_dunking:
		_draw_player_jump(base, s, flip, jersey_col, jersey_hi, shoe_col, p.is_dunking)
	else:
		_draw_player_stand(base, s, flip, jersey_col, jersey_hi, shoe_col, leg_swing, arm_swing)

func _draw_player_stand(base: Vector2, s: float, flip: float,
		jersey: Color, jersey_hi: Color, shoe: Color,
		leg_swing: float, arm_swing: float) -> void:
	# Legs
	var leg_w: float   = 5.0 * s
	var leg_h: float   = 18.0 * s
	var leg_top: float = base.y + 2.0 * s
	# Left leg (swing forward when moving)
	draw_rect(Rect2(base.x - 7.0 * s, leg_top + leg_swing,      leg_w, leg_h), jersey.darkened(0.25))
	# Right leg (swing back)
	draw_rect(Rect2(base.x + 2.0 * s, leg_top - leg_swing,      leg_w, leg_h), jersey.darkened(0.30))
	# Shoes
	draw_rect(Rect2(base.x - 9.0 * s,  leg_top + leg_swing + leg_h - 1.0,  9.0 * s, 4.0 * s), shoe)
	draw_rect(Rect2(base.x + 1.0 * s,  leg_top - leg_swing + leg_h - 1.0,  9.0 * s, 4.0 * s), shoe)

	# Torso/jersey
	var torso_w: float = 18.0 * s
	var torso_h: float = 20.0 * s
	var torso   := Rect2(base.x - torso_w * 0.5, base.y - 20.0 * s, torso_w, torso_h)
	draw_rect(torso, jersey)
	# Jersey highlight stripe
	draw_rect(Rect2(torso.position.x + 2.0 * s, torso.position.y + 2.0 * s,
		torso_w - 4.0 * s, 3.0 * s), jersey_hi)

	# Arms
	var arm_w: float = 4.0 * s
	var arm_h: float = 14.0 * s
	# Left arm (swings back with left leg)
	draw_rect(Rect2(base.x - 11.0 * s, base.y - 18.0 * s + arm_swing, arm_w, arm_h), COLOR_SKIN)
	# Right arm
	draw_rect(Rect2(base.x + 7.0 * s,  base.y - 18.0 * s - arm_swing, arm_w, arm_h), COLOR_SKIN)

	# Head
	draw_circle(base + Vector2(0.0, -30.0 * s), 9.0 * s, COLOR_SKIN)
	# Hair
	draw_arc(base + Vector2(0.0, -30.0 * s), 9.0 * s, PI + 0.3, TAU - 0.3, 10,
		Color(0.12, 0.08, 0.05), 4.0 * s)

func _draw_player_jump(base: Vector2, s: float, flip: float,
		jersey: Color, jersey_hi: Color, shoe: Color, is_dunk: bool) -> void:
	# Legs tucked
	draw_rect(Rect2(base.x - 9.0 * s, base.y + 2.0 * s,  7.0 * s, 12.0 * s), jersey.darkened(0.25))
	draw_rect(Rect2(base.x + 2.0 * s, base.y + 2.0 * s,  7.0 * s, 12.0 * s), jersey.darkened(0.30))
	draw_rect(Rect2(base.x - 9.0 * s, base.y + 13.0 * s, 8.0 * s, 3.5 * s), shoe)
	draw_rect(Rect2(base.x + 2.0 * s, base.y + 13.0 * s, 8.0 * s, 3.5 * s), shoe)

	# Torso
	var torso_w: float = 18.0 * s
	var torso_h: float = 20.0 * s
	draw_rect(Rect2(base.x - torso_w * 0.5, base.y - 20.0 * s, torso_w, torso_h), jersey)
	draw_rect(Rect2(base.x - torso_w * 0.5 + 2.0 * s, base.y - 18.0 * s, torso_w - 4.0 * s, 3.0 * s), jersey_hi)

	# Arms raised (dunk = fully extended above head)
	var arm_raise: float = -22.0 * s if is_dunk else -12.0 * s
	draw_rect(Rect2(base.x - 12.0 * s, base.y + arm_raise, 4.0 * s, 16.0 * s), COLOR_SKIN)
	draw_rect(Rect2(base.x + 8.0 * s,  base.y + arm_raise, 4.0 * s, 16.0 * s), COLOR_SKIN)

	# Head
	draw_circle(base + Vector2(0.0, -30.0 * s), 9.0 * s, COLOR_SKIN)
	draw_arc(base + Vector2(0.0, -30.0 * s), 9.0 * s, PI + 0.3, TAU - 0.3, 10,
		Color(0.12, 0.08, 0.05), 4.0 * s)

func _draw_player_knockdown(base: Vector2, s: float, flip: float, jersey: Color, shoe: Color) -> void:
	# Flat on the ground, horizontal
	var w: float = 30.0 * s
	var h: float = 10.0 * s
	draw_rect(Rect2(base.x - w * 0.5, base.y - h * 0.5, w, h), jersey.darkened(0.15))
	draw_circle(base + Vector2(w * 0.5 * flip * -0.8, 0.0), 8.0 * s, COLOR_SKIN)
	draw_rect(Rect2(base.x + w * 0.4 * flip, base.y - h * 0.3, 8.0 * s, 4.0 * s), shoe)

# ── Ball ─────────────────────────────────────────────────────────────────────

func _draw_ball(b: Ball) -> void:
	var s:  float  = _ds(b.ground_pos.y)
	var dp: Vector2 = Vector2(_px(b.ground_pos.x, b.ground_pos.y), b.ground_pos.y - b.z_height * s)

	# Motion trail
	if b.ball_state == Ball.BallState.IN_FLIGHT or b.ball_state == Ball.BallState.DUNKING:
		for i in 4:
			var t: float = float(i) / 4.0
			var tp: Vector2 = dp - b.direction * (20.0 - float(i) * 4.0) * s
			draw_circle(tp, (10.0 - float(i) * 1.5) * s, Color(1.0, 0.55, 0.1, 0.15 * t))

	# Ball body with shading
	var ball_r: float = 10.0 * s
	draw_circle(dp, ball_r, Color(1.0, 0.42, 0.08))
	draw_circle(dp + Vector2(-2.5 * s, -2.5 * s), ball_r * 0.55, Color(1.0, 0.65, 0.30, 0.5))
	draw_arc(dp, ball_r, 0.0, TAU, 14, Color(0.4, 0.18, 0.0, 0.7), 1.5)
	# Seam lines — rotate with travel direction for spin effect
	var seam_dir: Vector2 = b.direction if b.direction.length() > 0.1 else Vector2(1.0, 0.0)
	draw_line(dp - seam_dir * ball_r, dp + seam_dir * ball_r, Color(0.3, 0.12, 0.0, 0.5), 1.0)
	var seam_perp: Vector2 = seam_dir.rotated(PI * 0.5)
	draw_arc(dp, ball_r * 0.7, seam_perp.angle() + PI * 0.1, seam_perp.angle() + PI * 0.9, 8, Color(0.3, 0.12, 0.0, 0.5), 1.0)

# ── Popups ────────────────────────────────────────────────────────────────────

func _draw_popups() -> void:
	for raw in _popups:
		var pop: ScorePopup = raw as ScorePopup
		var alpha: float = clampf(pop.life * 1.2, 0.0, 1.0)
		var col := Color(pop.color.r, pop.color.g, pop.color.b, alpha)
		var font: Font = ThemeDB.fallback_font
		draw_string(font, pop.pos, pop.text, HORIZONTAL_ALIGNMENT_CENTER, -1, 32, col)

# ── HUD ───────────────────────────────────────────────────────────────────────

func _draw_hud() -> void:
	# Scoreboard bar at top — dark translucent panel
	var bar := Rect2(0.0, 0.0, 960.0, 72.0)
	draw_rect(bar, Color(0.0, 0.0, 0.0, 0.72))

	# Team color accents
	draw_rect(Rect2(0.0, 0.0, 240.0, 72.0),   Color(COLOR_TEAM0.r, COLOR_TEAM0.g, COLOR_TEAM0.b, 0.30))
	draw_rect(Rect2(720.0, 0.0, 240.0, 72.0), Color(COLOR_TEAM1.r, COLOR_TEAM1.g, COLOR_TEAM1.b, 0.30))

	var font: Font = ThemeDB.fallback_font

	# Team names
	draw_string(font, Vector2(20.0, 32.0),  "SEIRIN", HORIZONTAL_ALIGNMENT_LEFT,   -1, 22, Color(0.6, 0.75, 1.0))
	draw_string(font, Vector2(940.0, 32.0), "TOUOU",  HORIZONTAL_ALIGNMENT_RIGHT, -1, 22, Color(1.0, 0.6, 0.6))

	# Scores
	var s0: String = str(GameManager.score[0])
	var s1: String = str(GameManager.score[1])
	draw_string(font, Vector2(290.0, 52.0), s0, HORIZONTAL_ALIGNMENT_RIGHT, -1, 48, Color.WHITE)
	draw_string(font, Vector2(670.0, 52.0), s1, HORIZONTAL_ALIGNMENT_LEFT,  -1, 48, Color.WHITE)

	# Divider dash
	draw_string(font, Vector2(480.0, 52.0), "-", HORIZONTAL_ALIGNMENT_CENTER, -1, 36, Color(0.7, 0.7, 0.7))

	# Shot clock (prominent, center top)
	var sc: int = int(ceil(GameManager.shot_clock))
	var sc_col: Color = Color(1.0, 0.25, 0.1) if sc <= 5 else Color(1.0, 0.9, 0.2)
	draw_string(font, Vector2(480.0, 28.0), str(sc), HORIZONTAL_ALIGNMENT_CENTER, -1, 26, sc_col)

	# Game clock
	var secs: int = int(GameManager.game_clock)
	var clock_str: String = "%d:%02d" % [secs / 60, secs % 60]
	draw_string(font, Vector2(480.0, 58.0), clock_str, HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color(0.8, 0.8, 0.8))

	# Half / period
	var halves: Array[String] = ["1ST HALF", "2ND HALF", "OT", "2OT", "3OT", "4OT", "5OT"]
	var half_str: String = halves[clampi(GameManager.half - 1, 0, 6)]
	draw_string(font, Vector2(480.0, 14.0), half_str, HORIZONTAL_ALIGNMENT_CENTER, -1, 13, Color(0.6, 0.6, 0.6))

	# On-fire indicators — drawn flame shape instead of emoji
	for p in _players:
		if p.on_fire:
			var ox: float = 295.0 if p.team == 0 else 660.0
			_draw_flame_icon(Vector2(ox, 8.0), 12.0)

	# Possession indicator — colored dot below possessing team's score
	if GameManager.state == GameManager.GameState.PLAYING or \
			GameManager.state == GameManager.GameState.MADE_BASKET or \
			GameManager.state == GameManager.GameState.TIPOFF:
		var poss_x: float = 250.0 if GameManager.possession == 0 else 710.0
		var poss_col: Color = COLOR_TEAM0_LIGHT if GameManager.possession == 0 else COLOR_TEAM1_LIGHT
		draw_circle(Vector2(poss_x, 64.0), 5.0, poss_col)
		# Ball-handler marker: draw a small filled dot near ball carrier's name
		if _ball and _ball.holder != null:
			var bh: Player = _ball.holder as Player
			var bh_ox: float = 250.0 if bh.team == 0 else 710.0
			draw_circle(Vector2(bh_ox, 66.0), 3.5, Color.WHITE)

	# Steal-available indicator for active player
	var ap := _get_active_player()
	if ap and not ap.has_ball and ap.steal_cooldown <= 0.0:
		for opp in _players:
			if opp.team == ap.team or not opp.has_ball: continue
			if ap.position.distance_to(opp.position) < Player.STEAL_RANGE * 1.3:
				var sp: Vector2 = Vector2(_px(ap.position.x, ap.position.y), ap.position.y - ap.z_height * _ds(ap.position.y))
				var flash_a: float = 0.6 + 0.4 * sin(_walk_t * 8.0)
				draw_string(font, sp + Vector2(0.0, -85.0 * _ds(ap.position.y)), "STEAL!",
					HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color(0.2, 1.0, 0.4, flash_a))
				break

	# Controls hint at bottom
	draw_string(font, Vector2(480.0, 535.0),
		"[WASD] Move  [Space] Switch  [J] Pass/CallForBall  [K] Shoot/Steal  [L] Shove  [Shift+J] Alley-Oop",
		HORIZONTAL_ALIGNMENT_CENTER, -1, 12, Color(0.5, 0.5, 0.5, 0.7))

	# Fast break banner
	if GameManager.fast_break_team >= 0 and GameManager.fast_break_timer > 0.0:
		var fb_alpha: float = clampf(GameManager.fast_break_timer, 0.0, 1.0)
		var fb_col: Color = Color(COLOR_TEAM0.r, COLOR_TEAM0.g, COLOR_TEAM0.b, fb_alpha * 0.85) \
			if GameManager.fast_break_team == 0 \
			else Color(COLOR_TEAM1.r, COLOR_TEAM1.g, COLOR_TEAM1.b, fb_alpha * 0.85)
		draw_string(font, Vector2(480.0, 100.0), "FAST BREAK!",
			HORIZONTAL_ALIGNMENT_CENTER, -1, 28, fb_col)

func _draw_flame_icon(pos: Vector2, size: float) -> void:
	# Draw a simple flame shape using circles
	draw_circle(pos + Vector2(0.0, size * 0.1), size * 0.55, Color(1.0, 0.3, 0.0, 0.95))
	draw_circle(pos + Vector2(-size * 0.2, 0.0), size * 0.35, Color(1.0, 0.55, 0.0, 0.9))
	draw_circle(pos + Vector2(size * 0.2, 0.0),  size * 0.35, Color(1.0, 0.55, 0.0, 0.9))
	draw_circle(pos + Vector2(0.0, -size * 0.35), size * 0.28, Color(1.0, 0.85, 0.1, 0.95))

func _draw_overlay() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color(0, 0, 0, _overlay_alpha * 0.7))
	var font: Font = ThemeDB.fallback_font
	draw_string(font, Vector2(480.0, 240.0), _overlay_text,
		HORIZONTAL_ALIGNMENT_CENTER, -1, 56, Color(1.0, 0.85, 0.0, _overlay_alpha))
	if _overlay_sub != "":
		draw_string(font, Vector2(480.0, 306.0), _overlay_sub,
			HORIZONTAL_ALIGNMENT_CENTER, -1, 28, Color(1.0, 1.0, 1.0, _overlay_alpha))

# ── Entities ──────────────────────────────────────────────────────────────────

func _spawn_entities() -> void:
	var diff: int = int(GameManager.match_config.get("difficulty", 1))

	var ball_scn: PackedScene = load("res://scenes/Ball.tscn")
	_ball = ball_scn.instantiate() as Ball
	add_child(_ball)
	_ball.ground_pos = Vector2(480, 275)
	_ball.basket_scored.connect(_on_basket_scored)
	_ball.basket_missed_shot.connect(_on_basket_missed)
	_ball.ball_caught.connect(_on_ball_caught)

	var player_scn: PackedScene = load("res://scenes/Player.tscn")

	var p1: Player = player_scn.instantiate() as Player
	add_child(p1)
	p1.position = Vector2(350, 255)
	p1.setup(Characters.get_player("kagami"), 0, 0)
	p1.is_human_controlled = true
	p1.is_active = true
	_players.append(p1)

	var p2: Player = player_scn.instantiate() as Player
	add_child(p2)
	p2.position = Vector2(310, 310)
	p2.setup(Characters.get_player("kuroko"), 0, 1)
	p2.is_human_controlled = true
	p2.ai_role   = Player.AiRole.TEAMMATE   # Kuroko uses teammate AI when off-ball
	p2._difficulty = diff
	_players.append(p2)

	var p3: Player = player_scn.instantiate() as Player
	add_child(p3)
	p3.position = Vector2(620, 255)
	p3.setup(Characters.get_player("aomine"), 1, 0)
	p3.is_ai = true
	p3._difficulty = diff
	_players.append(p3)

	var p4: Player = player_scn.instantiate() as Player
	add_child(p4)
	p4.position = Vector2(660, 310)
	p4.setup(Characters.get_player("wakamatsu"), 1, 1)
	p4.is_ai = true
	p4._difficulty = diff
	_players.append(p4)

	_turbo_trails.clear()
	for p in _players:
		_turbo_trails.append([])
		p._ball_ref    = _ball
		p._all_players = _players
		p.ai_push_succeeded.connect(_on_push)
		# All AI-capable players (ai=true OR human teammate running off-ball AI)
		if p.is_ai or (p.is_human_controlled and p.ai_role == Player.AiRole.TEAMMATE):
			p.ai_shoot_requested.connect(_on_ai_shoot)
			p.ai_pass_requested.connect(_on_ai_pass)
			p.ai_steal_succeeded.connect(_on_ai_steal)

# ── Tip-off ───────────────────────────────────────────────────────────────────

func _begin_tipoff() -> void:
	GameManager.change_state(GameManager.GameState.TIPOFF)
	_show_overlay("KUROKO JAM", "TIP-OFF!", 0.0)
	_ball.ball_state = Ball.BallState.DEAD
	_ball.ground_pos = Vector2(480, 275)
	await get_tree().create_timer(1.8).timeout
	_hide_overlay()
	await get_tree().create_timer(0.4).timeout
	# I-13: directly hand to team 0's active player instead of scramble
	var tip_winner: Player = null
	for p in _players:
		if p.team == 0 and p.is_active:
			tip_winner = p
			break
	if tip_winner == null:
		for p in _players:
			if p.team == 0:
				tip_winner = p
				break
	if tip_winner:
		_ball.ground_pos = tip_winner.position
		_ball.z_height   = 0.0
		_ball.z_vel      = 0.0
		_ball.direction  = Vector2.ZERO
		_ball.ball_state = Ball.BallState.DEAD
		_ball.pickup(tip_winner)
		tip_winner.is_active = true
	else:
		_ball.ground_pos = Vector2(480, 275)
		_ball.z_height   = 0.0
		_ball.z_vel      = 320.0
		_ball.direction  = Vector2.ZERO
		_ball.ball_state = Ball.BallState.LOOSE
	GameManager.change_state(GameManager.GameState.PLAYING)
	GameManager.set_possession(0)

# ── Ball pickup / dunk / block ────────────────────────────────────────────────

func _check_ball_pickup() -> void:
	if not _ball or _ball.ball_state != Ball.BallState.LOOSE:
		return
	var best_dist := 44.0
	var best_p: Player = null
	for p in _players:
		if p.is_knocked_down or p.stun_timer > 0.0:
			continue
		var d := p.position.distance_to(_ball.ground_pos)
		if d < best_dist and _ball.z_height < 50.0:
			best_dist = d
			best_p    = p
	if best_p:
		_ball.pickup(best_p)
		# If human catches the ball, activate them and deactivate old holder
		if best_p.is_human_controlled:
			for p in _players:
				if p.team == best_p.team and p != best_p:
					p.is_active = false
			best_p.is_active = true
		# I-01: always reset shot clock on any pickup (includes offensive rebounds)
		GameManager.set_possession(best_p.team)
		# Fast break: defensive rebound (ball near defender's rim)
		var near_left  := _ball.ground_pos.distance_to(RIM_LEFT)  < 200.0
		var near_right := _ball.ground_pos.distance_to(RIM_RIGHT) < 200.0
		if near_left and best_p.team == 0:
			GameManager.trigger_fast_break(0)
		elif near_right and best_p.team == 1:
			GameManager.trigger_fast_break(1)

func _check_oop_catch() -> void:
	for p in _players:
		if p.has_ball and p.is_oop_cutting:
			p.is_oop_cutting = false
			p.pass_requested = false
			var rim := RIM_RIGHT if p.team == 0 else RIM_LEFT
			if p.position.distance_to(rim) < 210.0:
				p.start_dunk(rim)
				_announce("ALLEY-OOP!")  # announce only on actual catch
				_shake(0.35, 8.0)
				_flash(Color(1.0, 0.6, 0.0), 0.35)
				_crowd_pop = 0.9
				SFX.play("alley_oop")  # I-17

func _check_dunk_complete() -> void:
	for p in _players:
		if not p.is_dunking:
			continue
		if p.position.distance_to(p.dunk_target) < 18.0:
			p.is_dunking = false
			var rim: Vector2 = p.dunk_target
			var chance := Shots.calc_dunk_chance(p, rim, _players)
			_ball.dunk(p.position, p.z_height + 20.0, rim, chance, p)
			_announce("BOOMSHAKALAKA!")
			_shake(0.5, 11.0)
			_flash(Color(1.0, 0.6, 0.0), 0.4)

func _check_block_attempt() -> void:
	if not _ball:
		return
	if _ball.ball_state != Ball.BallState.IN_FLIGHT and _ball.ball_state != Ball.BallState.DUNKING:
		return
	for p in _players:
		# block_cooldown > 0 means this jump already used its one roll
		if not p.is_jumping or p.block_cooldown > 0.0:
			continue
		var shooter: Player = _ball.last_shooter
		if shooter == null or shooter.team == p.team:
			continue
		var d: float = _ball.ground_pos.distance_to(p.position)
		if d < Player.BLOCK_RANGE and p.z_height > 30.0:
			p.block_cooldown = 0.9   # one roll per jump regardless of outcome
			var block_chance := float(p.stats.get("block", 5)) / 10.0 * 0.55
			if randf() < block_chance:
				_ball.deflect(p)
				_announce(_random_block_phrase())
				_shake(0.25, 5.0)
				_crowd_pop = 0.5
				SFX.play("block")  # I-17
			break

# I-06: passes are now interceptable — defender close to ball path steals it
func _check_pass_interception() -> void:
	if not _ball or _ball.ball_state != Ball.BallState.PASSING or _ball._is_oop:
		return
	if _ball.pass_target == null:
		return
	for p in _players:
		if p.is_knocked_down or p.stun_timer > 0.0:
			continue
		if p.team == _ball.pass_target.team:
			continue
		var d: float = p.position.distance_to(_ball.ground_pos)
		if d < 30.0 and _ball.z_height < 55.0:
			if _ball.pass_target.is_oop_cutting:
				_ball.pass_target.is_oop_cutting = false
			_ball.pass_target = null
			_ball.holder      = null
			_ball.z_height    = 20.0
			_ball.z_vel       = 70.0
			_ball.direction   = Vector2(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5)).normalized() * 0.3
			_ball.ground_pos  = p.position
			_ball.ball_state  = Ball.BallState.LOOSE
			_ball.last_touched_team = p.team
			GameManager.set_possession(p.team)
			GameManager.trigger_fast_break(p.team)
			_announce(_random_steal_phrase())
			_shake(0.15, 4.0)
			SFX.play("steal")
			return

# ── Input ─────────────────────────────────────────────────────────────────────

func _input(event: InputEvent) -> void:
	if GameManager.state != GameManager.GameState.PLAYING:
		if GameManager.state == GameManager.GameState.HALFTIME or \
				GameManager.state == GameManager.GameState.GAME_OVER:
			if event.is_action_pressed("action_shoot"):
				if GameManager.state == GameManager.GameState.GAME_OVER:
					GameManager.reset_game()
					get_tree().reload_current_scene()
				else:
					_dismiss_halftime()
		return

	if event.is_action_pressed("switch_player"):
		_switch_active_player()
	if event.is_action_pressed("action_pass"):
		var apj := _get_active_player()
		if apj and apj.has_ball:
			_human_pass()
		elif apj:
			# J while not holding: call for the ball (toggles pass_requested)
			apj.pass_requested = not apj.pass_requested
	if event.is_action_pressed("action_shoot"):
		var ap := _get_active_player()
		if not ap:
			return
		if ap.has_ball:
			_human_shoot_or_dunk(ap)
		else:
			_human_steal_or_jump(ap)
	if event.is_action_pressed("action_special"):
		var ap := _get_active_player()
		if ap:
			ap.try_push(_players)

func _switch_active_player() -> void:
	var humans: Array[Player] = []
	for p in _players:
		if p.is_human_controlled:
			humans.append(p)
	if humans.size() < 2:
		return

	# Find the best switch target based on game context
	var carrier: Player = _ball.holder as Player if _ball.ball_state == Ball.BallState.HELD else null
	var best_target: Player = null

	if _ball.ball_state == Ball.BallState.LOOSE:
		# Switch to whoever is nearest the loose ball
		var best_dist := 9999.0
		for p in humans:
			if not p.is_active:
				var d := p.position.distance_to(_ball.ground_pos)
				if d < best_dist:
					best_dist = d
					best_target = p
	elif carrier != null and carrier.team != humans[0].team:
		# Defense: switch to human nearest the ball carrier
		var best_dist := 9999.0
		for p in humans:
			if not p.is_active:
				var d := p.position.distance_to(carrier.position)
				if d < best_dist:
					best_dist = d
					best_target = p
	else:
		# Offense / default: switch to next in array
		for p in humans:
			if not p.is_active:
				best_target = p
				break

	if best_target:
		for p in humans:
			p.is_active = false
		best_target.is_active = true

func _human_pass() -> void:
	var ap := _get_active_player()
	if not ap or not ap.has_ball:
		return
	# Pick target: teammate closest to the direction we're facing
	var target: Player = null
	var best_dot := -2.0
	for p in _players:
		if p.team != ap.team or p == ap: continue
		var to_p: Vector2 = (p.position - ap.position).normalized()
		var d: float = ap.face_dir.dot(to_p)
		if d > best_dot:
			best_dot = d
			target   = p
	if not target:
		return
	var attack_rim := RIM_RIGHT if ap.team == 0 else RIM_LEFT
	# Alley-oop: hold turbo + pass, teammate within 220px of rim
	if Input.is_action_pressed("turbo") and target.position.distance_to(attack_rim) < 220.0:
		target.is_oop_cutting = true
		target.pass_requested = false
		_ball.lob_to(ap.position, ap.z_height + 20.0, target, attack_rim, ap)
		# Switch active to the cutter so player can guide the oop run
		ap.is_active     = false
		target.is_active = true
		return
	target.pass_requested = false
	_ball.pass_to(ap.position, ap.z_height + 20.0, target, ap)
	# Keep passer active during flight; _check_ball_pickup activates catcher on pickup

func _human_shoot_or_dunk(player: Player) -> void:
	var attack_rim := RIM_RIGHT if player.team == 0 else RIM_LEFT
	var dist := player.position.distance_to(attack_rim)
	# Stat-driven dunk range: base 95 + dunk_stat * 8 (elite dunkers can go from further)
	var dunk_stat: float = float(player.stats.get("dunk", 5))
	var stat_dunk_range: float = DUNK_RANGE + dunk_stat * 8.0
	if dist < stat_dunk_range and not player.is_jumping:
		player.start_dunk(attack_rim)
	else:
		var chance := Shots.calc_chance(player, attack_rim, _players)
		_ball.shoot(player.position, player.z_height + 20.0, attack_rim, chance, player)
		if dist > Ball.THREE_POINT_DIST:
			_announce(_random_three_phrase())

func _human_steal_or_jump(player: Player) -> void:
	if player.steal_cooldown > 0.0:
		if not player.is_jumping:
			player.jump()
		return
	for opp in _players:
		if opp.team == player.team or not opp.has_ball:
			continue
		if player.position.distance_to(opp.position) < Player.STEAL_RANGE * 1.3:
			player.steal_cooldown = 1.5
			var steal: float = float(player.stats.get("steal", 5)) / 10.0
			var spd: float   = float(opp.stats.get("speed", 5)) / 10.0
			var chance: float = clampf(steal * 0.6 - spd * 0.1, 0.05, 0.85)  # I-15: floor at 5%
			if randf() < chance:
				_do_steal(player, opp)
			else:
				_announce("NO GOOD!")
			return
	if not player.is_jumping:
		player.jump()

func _do_steal(thief: Player, victim: Player) -> void:
	victim.has_ball   = false
	victim.stun_timer = 0.6
	_ball.holder      = null
	_ball.ground_pos  = victim.position
	_ball.z_height    = 22.0
	_ball.z_vel       = 90.0
	_ball.direction   = (thief.position - victim.position).normalized() * 0.4
	_ball.ball_state  = Ball.BallState.LOOSE
	GameManager.set_possession(thief.team)
	GameManager.trigger_fast_break(thief.team)
	_announce(_random_steal_phrase())
	_shake(0.2, 5.0)
	SFX.play("steal")  # I-17

# ── Push ──────────────────────────────────────────────────────────────────────

func _on_push(_pusher: Player, victim: Player) -> void:
	victim.is_knocked_down = true
	victim.knockdown_timer = 1.2
	if victim.has_ball:
		victim.has_ball  = false
		_ball.holder     = null
		_ball.ground_pos = victim.position + Vector2(randf_range(-30, 30), randf_range(-20, 20))
		_ball.z_height   = 18.0
		_ball.z_vel      = 60.0
		_ball.ball_state = Ball.BallState.LOOSE
	_shake(0.15, 4.0)
	_announce("SHOVED!")
	SFX.play("push")  # I-17

# ── AI signals ────────────────────────────────────────────────────────────────

func _on_ball_caught(receiver: Player) -> void:
	# NBA Jam style: control always follows the ball to whoever caught the pass
	if receiver.is_human_controlled:
		for p in _players:
			if p.team == receiver.team and p != receiver:
				p.is_active = false
		receiver.is_active = true

func _on_ai_pass(passer: Player, target: Player) -> void:
	if not passer.has_ball:
		return
	target.pass_requested = false
	_ball.pass_to(passer.position, passer.z_height + 20.0, target, passer)
	passer.is_active  = false
	target.is_active  = target.is_human_controlled

func _on_ai_shoot(player: Player) -> void:
	if not player.has_ball:
		return  # stale signal; player no longer holds the ball
	var attack_rim := RIM_LEFT if player.team == 1 else RIM_RIGHT
	var dist := player.position.distance_to(attack_rim)
	var dunk_stat: float = float(player.stats.get("dunk", 5))
	var stat_dunk_range: float = DUNK_RANGE + dunk_stat * 8.0
	if dist < stat_dunk_range and not player.is_jumping:
		player.start_dunk(attack_rim)
	else:
		var chance := Shots.calc_chance(player, attack_rim, _players)
		_ball.shoot(player.position, player.z_height + 20.0, attack_rim, chance, player)
		if dist > Ball.THREE_POINT_DIST:
			_announce(_random_three_phrase())

func _on_ai_steal(thief: Player, victim: Player) -> void:
	if not victim.has_ball or _ball.holder != victim:
		return
	_do_steal(thief, victim)

# ── Basket scored / missed ────────────────────────────────────────────────────

func _on_basket_scored(team: int, points: int, is_dunk: bool, scorer: Player) -> void:
	GameManager.basket_made(scorer, points)
	GameManager.extinguish_fire_for_team(1 - team, _players)
	# I-12: clear heating-up streaks of the defending team on opponent basket
	for p in _players:
		if p.team != team and not p.on_fire and p.consecutive_makes > 0:
			p.consecutive_makes = 0

	if is_dunk:
		_shake(0.6, 13.0)
		_flash(Color(1.0, 0.5, 0.0), 0.5)
		_crowd_pop = 1.0
		SFX.play("dunk", -3.0)  # I-17
	else:
		_shake(0.4, 6.0)
		SFX.play("swish", -3.0)  # I-17
		if points == 3:
			_crowd_pop = 0.8

	# Spawn popup near the scoring rim (perspective-projected)
	var score_rim := RIM_RIGHT if team == 0 else RIM_LEFT
	var rim_sx: float = _px(score_rim.x, score_rim.y)
	var pop_col := Color(0.3, 1.0, 0.5) if team == 0 else Color(1.0, 0.45, 0.45)
	_spawn_popup("+%d" % points, Vector2(rim_sx, score_rim.y - 30.0), pop_col)

	if scorer != null and scorer.on_fire:
		_announce(_random_fire_phrase())
	elif is_dunk:
		_announce(_random_dunk_phrase())
	elif points == 3:
		_announce(_random_three_phrase())
	else:
		_announce(_random_make_phrase())

	await get_tree().create_timer(1.2).timeout
	_reset_after_score(team)

func _on_basket_missed(scorer: Player) -> void:
	GameManager.basket_missed(scorer)

func _random_make_phrase() -> String:
	var pool: Array[String] = ["SWISH!", "NOTHING BUT NET!", "OH MY!", "IS IT THE SHOES?!", "RAZZLE DAZZLE!", "NICE BUCKET!", "OH, HE'S GOOD!", "GOOD HANDS!"]
	return _non_repeat_pick(pool)

func _random_dunk_phrase() -> String:
	var pool: Array[String] = ["BOOMSHAKALAKA!", "HE'S ON FIRE!", "DOWN AND DIRTY!", "DOES NOT WANT!", "MONSTER JAM!", "SKYING HIGH!"]
	return _non_repeat_pick(pool)

func _random_three_phrase() -> String:
	var pool: Array[String] = ["FROM DOWNTOWN!", "FROM WAY DOWNTOWN!", "IT'S GOOD!", "BUZZ! GONE!", "NOTHING BUT CASH!", "TRIPLE THREAT!"]
	return _non_repeat_pick(pool)

func _random_fire_phrase() -> String:
	var pool: Array[String] = ["HE'S ON FIRE!", "IS ANYONE GONNA STOP HIM?!", "HE CAN'T BE STOPPED!", "UNSTOPPABLE!"]
	return _non_repeat_pick(pool)

func _random_block_phrase() -> String:
	var pool: Array[String] = ["REJECTED!", "GET THAT OUTTA HERE!", "DENIED!", "NO WAY!", "SWATTED!"]
	return _non_repeat_pick(pool)

func _random_steal_phrase() -> String:
	var pool: Array[String] = ["STOLEN!", "PICK-SIX!", "NICE HANDS!", "LIGHT'S OUT!", "HE TOOK IT!"]
	return _non_repeat_pick(pool)

func _non_repeat_pick(pool: Array[String]) -> String:
	if pool.size() == 1:
		return pool[0]
	var pick := pool[randi() % pool.size()]
	var attempts := 0
	while pick == _last_announce and attempts < 5:
		pick = pool[randi() % pool.size()]
		attempts += 1
	return pick

func _reset_after_score(scoring_team: int) -> void:
	var inbound_team := 1 - scoring_team
	_ball.z_height   = 0.0
	_ball.z_vel      = 0.0
	_ball.direction  = Vector2.ZERO
	_ball.ball_state = Ball.BallState.LOOSE
	_ball.holder     = null

	var baseline_x: float = 50.0 if scoring_team == 1 else 910.0
	var inbounder: Player = null
	var inbound_idx := 0
	for p in _players:
		if p.team != inbound_team:
			continue
		if inbounder == null:
			inbounder = p
			p.position = Vector2(baseline_x, 275.0)
		else:
			# Second player lines up nearby so they're immediately in play
			var side_y: float = 275.0 + (60.0 if inbound_idx % 2 == 0 else -60.0)
			p.position = Vector2(baseline_x + (25.0 if baseline_x < 480.0 else -25.0), side_y)
		inbound_idx += 1
	if inbounder:
		_ball.ground_pos   = inbounder.position
		_ball.pickup(inbounder)
		if inbounder.is_human_controlled:
			inbounder.is_active = true

	GameManager.set_possession(inbound_team)
	GameManager.change_state(GameManager.GameState.PLAYING)

# ── Fire changed ──────────────────────────────────────────────────────────────

func _on_fire_changed(player: Player, active: bool) -> void:
	var projected_pos: Vector2 = Vector2(
		_px(player.position.x, player.position.y),
		player.position.y - player.z_height * _ds(player.position.y) - 60.0)
	if active:
		_flash(Color(1.0, 0.35, 0.0), 0.7)
		_announce("HE'S ON FIRE!")
		_spawn_popup("ON FIRE!", projected_pos, Color(1.0, 0.6, 0.0))
		_crowd_pop = 1.0
		_shake(0.2, 4.0)
		SFX.play("fire")  # I-17
	elif player.consecutive_makes == 2:
		_announce("HEATING UP!")
		_spawn_popup("HEATING UP", projected_pos, Color(1.0, 0.78, 0.0))
	else:
		# Fire extinguished (by miss or opponent score)
		_announce("THE FIRE'S OUT!")
		_spawn_popup("COOLED DOWN", projected_pos, Color(0.5, 0.8, 1.0))

# ── Shot clock ────────────────────────────────────────────────────────────────

func _on_shot_clock_violated() -> void:
	_announce("SHOT CLOCK!")
	_shake(0.2, 4.0)
	# E1-S2: directly hand ball to awarded team to prevent re-grab race
	var awarded_team := GameManager.possession   # already flipped by GameManager
	var bx: float = 50.0 if awarded_team == 1 else 910.0
	var inbounder: Player = null
	for p in _players:
		if p.team == awarded_team and not p.is_knocked_down:
			inbounder = p
			break
	if inbounder:
		inbounder.position = Vector2(bx, 275.0)
		_ball.z_height     = 0.0
		_ball.z_vel        = 0.0
		_ball.direction    = Vector2.ZERO
		_ball.holder       = null
		_ball.ball_state   = Ball.BallState.DEAD
		_ball.pickup(inbounder)
		if inbounder.is_human_controlled:
			inbounder.is_active = true
	else:
		_ball.holder     = null
		_ball.ball_state = Ball.BallState.LOOSE
		_ball.ground_pos = Vector2(bx, 275.0)
		_ball.z_height   = 0.0

# ── State transitions ─────────────────────────────────────────────────────────

func _on_state_changed(new_state: int) -> void:
	if new_state == GameManager.GameState.HALFTIME:
		_show_overlay("HALFTIME", "%d  -  %d\n[K] to continue" % [GameManager.score[0], GameManager.score[1]], 0.90)
	elif new_state == GameManager.GameState.GAME_OVER:
		var winner: int = 0 if GameManager.score[0] > GameManager.score[1] else 1
		var w_name: String = "SEIRIN" if winner == 0 else "TOUOU"
		_show_overlay(w_name + " WINS!", "FINAL:  %d  -  %d\n[K] to restart" % [GameManager.score[0], GameManager.score[1]], 0.95)

func _on_score_updated(_home: int, _away: int) -> void:
	pass  # scores drawn procedurally in _draw_hud()

func _dismiss_halftime() -> void:
	_hide_overlay()
	await get_tree().create_timer(0.4).timeout
	_ball.ground_pos = Vector2(480, 275)
	_ball.z_height   = 0.0
	_ball.z_vel      = 320.0
	_ball.direction  = Vector2.ZERO
	_ball.ball_state = Ball.BallState.LOOSE
	GameManager.change_state(GameManager.GameState.PLAYING)
	GameManager.set_possession(1 - (GameManager.last_scored_team if GameManager.last_scored_team >= 0 else 0))

# ── Overlay helpers ───────────────────────────────────────────────────────────

func _show_overlay(title: String, sub: String, target_alpha: float) -> void:
	_overlay_text = title
	_overlay_sub  = sub
	if _overlay_tween:
		_overlay_tween.kill()
	_overlay_tween = create_tween()
	_overlay_tween.tween_property(self, "_overlay_alpha", target_alpha, 0.5)

func _hide_overlay() -> void:
	if _overlay_tween:
		_overlay_tween.kill()
	_overlay_tween = create_tween()
	_overlay_tween.tween_property(self, "_overlay_alpha", 0.0, 0.4)

# ── Visual helpers ────────────────────────────────────────────────────────────

func _announce(text: String) -> void:
	if not _announce_label:
		return
	_last_announce = text
	if _announce_tween:
		_announce_tween.kill()
	_announce_label.text = text
	_announce_label.modulate = Color(1, 1, 0, 1)
	_announce_tween = create_tween()
	_announce_tween.tween_interval(1.2)
	_announce_tween.tween_property(_announce_label, "modulate", Color(1, 1, 0, 0), 0.6)

func _shake(duration: float, strength: float) -> void:
	_shake_timer    = duration
	_shake_strength = strength

func _flash(col: Color, duration: float) -> void:
	_flash_color = col
	_flash_timer = duration

func _get_active_player() -> Player:
	for p in _players:
		if p.is_active and p.is_human_controlled:
			return p
	return null
