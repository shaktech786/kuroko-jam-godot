extends Node

enum GameState { MENU, TEAM_SELECT, TIPOFF, PLAYING, MADE_BASKET, HALFTIME, GAME_OVER }

const HALF_LENGTH := 120.0
const SHOT_CLOCK_LENGTH := 24.0

var state: GameState = GameState.MENU
var score := [0, 0]          # [home, away]
var half := 1
var game_clock := HALF_LENGTH
var shot_clock := SHOT_CLOCK_LENGTH
var possession := 0          # 0 = home, 1 = away
var on_fire := [false, false]
var consecutive_makes := [0, 0]

signal state_changed(new_state: GameState)
signal score_updated(home: int, away: int)
signal on_fire_changed(team: int, active: bool)
signal possession_changed(team: int)
signal shot_clock_reset

func _ready() -> void:
	pass

func _process(delta: float) -> void:
	if state != GameState.PLAYING:
		return
	game_clock -= delta
	shot_clock -= delta
	if shot_clock <= 0.0:
		_shot_clock_violation()
	if game_clock <= 0.0:
		_end_half()

func change_state(new_state: GameState) -> void:
	state = new_state
	emit_signal("state_changed", new_state)

func basket_made(team: int, points: int) -> void:
	score[team] += points
	consecutive_makes[team] += 1
	consecutive_makes[1 - team] = 0
	if consecutive_makes[team] >= 3 and not on_fire[team]:
		on_fire[team] = true
		emit_signal("on_fire_changed", team, true)
	emit_signal("score_updated", score[0], score[1])
	change_state(GameState.MADE_BASKET)

func basket_missed(team: int) -> void:
	consecutive_makes[team] = 0
	if on_fire[team]:
		on_fire[team] = false
		emit_signal("on_fire_changed", team, false)

func set_possession(team: int) -> void:
	possession = team
	shot_clock = SHOT_CLOCK_LENGTH
	emit_signal("possession_changed", team)
	emit_signal("shot_clock_reset")

func _shot_clock_violation() -> void:
	set_possession(1 - possession)

func _end_half() -> void:
	if half == 1:
		half = 2
		game_clock = HALF_LENGTH
		change_state(GameState.HALFTIME)
	else:
		change_state(GameState.GAME_OVER)

func reset_game() -> void:
	score = [0, 0]
	half = 1
	game_clock = HALF_LENGTH
	shot_clock = SHOT_CLOCK_LENGTH
	possession = 0
	on_fire = [false, false]
	consecutive_makes = [0, 0]
