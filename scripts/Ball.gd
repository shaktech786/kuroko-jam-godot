extends Node2D
class_name Ball

const GRAVITY := 600.0
const HORIZONTAL_SPEED := 340.0
const BOUNCE_DAMPEN := 0.55
const RIM_HEIGHT := 80.0
const RIM_RADIUS := 22.0
const MAX_RIM_BOUNCES := 4

enum BallState { HELD, IN_FLIGHT, LOOSE, DEAD }

var ball_state: BallState = BallState.LOOSE
var ground_pos: Vector2 = Vector2(480, 270)
var z_height: float = 0.0
var z_vel: float = 0.0
var direction: Vector2 = Vector2.ZERO
var target_rim: Vector2 = Vector2.ZERO
var rim_bounces: int = 0
var holder = null

signal basket_scored(team: int, points: int)

func pickup(player) -> void:
	holder = player
	ball_state = BallState.HELD
	player.has_ball = true

func shoot(from_pos: Vector2, from_z: float, rim_pos: Vector2) -> void:
	ground_pos = from_pos
	z_height = from_z
	target_rim = rim_pos
	direction = (rim_pos - from_pos).normalized()
	var dist := from_pos.distance_to(rim_pos)
	var flight_time := dist / HORIZONTAL_SPEED
	z_vel = (RIM_HEIGHT - from_z) / flight_time + 0.5 * GRAVITY * flight_time
	ball_state = BallState.IN_FLIGHT
	rim_bounces = 0
	if holder:
		holder.has_ball = false
		holder = null

func _physics_process(delta: float) -> void:
	match ball_state:
		BallState.HELD:
			if holder:
				ground_pos = holder.position
				z_height = holder.z_height + 20.0
		BallState.IN_FLIGHT:
			_simulate_flight(delta)
		BallState.LOOSE:
			_simulate_loose(delta)

func _simulate_flight(delta: float) -> void:
	z_vel -= GRAVITY * delta
	z_height += z_vel * delta
	ground_pos += direction * HORIZONTAL_SPEED * delta

	if ground_pos.distance_to(target_rim) < RIM_RADIUS:
		if abs(z_height - RIM_HEIGHT) < 20.0:
			_on_rim_hit()
		elif z_height < 0.0:
			z_height = 0.0
			ball_state = BallState.LOOSE

func _on_rim_hit() -> void:
	rim_bounces += 1
	var clean_entry := z_vel < -80.0 and ground_pos.distance_to(target_rim) < 10.0
	if clean_entry or rim_bounces >= 2:
		_score_basket()
	elif rim_bounces >= MAX_RIM_BOUNCES:
		ball_state = BallState.LOOSE
	else:
		z_vel = abs(z_vel) * BOUNCE_DAMPEN
		direction = (direction * -1.0 + Vector2(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4))).normalized()

func _score_basket() -> void:
	var team := 0 if target_rim.x > 480.0 else 1
	var points := 3 if ground_pos.distance_to(target_rim) > 180.0 else 2
	ball_state = BallState.DEAD
	emit_signal("basket_scored", team, points)

func _simulate_loose(delta: float) -> void:
	z_vel -= GRAVITY * delta
	z_height = max(0.0, z_height + z_vel * delta)
	if z_height <= 0.0:
		z_vel = 0.0
	direction = direction.move_toward(Vector2.ZERO, 120.0 * delta)
	ground_pos += direction * 80.0 * delta
	ground_pos.x = clamp(ground_pos.x, 50.0, 910.0)
	ground_pos.y = clamp(ground_pos.y, 100.0, 450.0)
