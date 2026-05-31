extends Node2D
class_name Player

const GRAVITY := 600.0
const JUMP_VEL := 320.0
const BASE_SPEED := 80.0
const SPEED_PER_STAT := 14.0
const TURBO_MULT := 1.55
const TURBO_DRAIN := 0.4
const TURBO_REGEN_NORMAL := 0.2
const TURBO_REGEN_COOLDOWN := 0.1
const TURBO_COOLDOWN_THRESHOLD := 0.3

enum TurboState { NORMAL, TURBO, COOLDOWN }

var stats: Dictionary = {}
var team: int = 0
var player_index: int = 0
var is_human_controlled: bool = false
var is_active: bool = false

var turbo_state: TurboState = TurboState.NORMAL
var turbo_meter: float = 1.0

var z_height: float = 0.0
var z_vel: float = 0.0
var is_jumping: bool = false

var has_ball: bool = false
var on_fire: bool = false
var special_ready: bool = true

var move_speed: float:
	get: return (BASE_SPEED + stats.get("speed", 5) * SPEED_PER_STAT) * _turbo_factor()

func _turbo_factor() -> float:
	return TURBO_MULT if turbo_state == TurboState.TURBO else 1.0

func _physics_process(delta: float) -> void:
	_update_turbo(delta)
	_update_z(delta)
	if is_human_controlled and is_active:
		_handle_input(delta)

func _handle_input(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_action_pressed("move_up"):    dir.y -= 1.0
	if Input.is_action_pressed("move_down"):  dir.y += 1.0
	if Input.is_action_pressed("move_left"):  dir.x -= 1.0
	if Input.is_action_pressed("move_right"): dir.x += 1.0

	if dir != Vector2.ZERO:
		position += dir.normalized() * move_speed * delta
	else:
		# Friction
		pass

	# Clamp to court bounds
	position.x = clamp(position.x, 50.0, 910.0)
	position.y = clamp(position.y, 100.0, 450.0)

	if Input.is_action_just_pressed("action_shoot") and not is_jumping and not has_ball:
		jump()

func _update_turbo(delta: float) -> void:
	match turbo_state:
		TurboState.NORMAL:
			turbo_meter = min(1.0, turbo_meter + TURBO_REGEN_NORMAL * delta)
			if is_human_controlled and is_active and Input.is_action_pressed("turbo") and turbo_meter > 0.1:
				turbo_state = TurboState.TURBO
		TurboState.TURBO:
			turbo_meter -= TURBO_DRAIN * delta
			if turbo_meter <= 0.0:
				turbo_meter = 0.0
				turbo_state = TurboState.COOLDOWN
		TurboState.COOLDOWN:
			turbo_meter = min(1.0, turbo_meter + TURBO_REGEN_COOLDOWN * delta)
			if turbo_meter >= TURBO_COOLDOWN_THRESHOLD:
				turbo_state = TurboState.NORMAL

func _update_z(delta: float) -> void:
	if z_height > 0.0 or z_vel > 0.0:
		z_vel -= GRAVITY * delta
		z_height = max(0.0, z_height + z_vel * delta)
		if z_height == 0.0:
			z_vel = 0.0
			is_jumping = false

func jump() -> void:
	if is_jumping:
		return
	z_vel = JUMP_VEL
	is_jumping = true

func setup(character_stats: Dictionary, team_index: int, index: int) -> void:
	stats = character_stats
	team = team_index
	player_index = index
