extends Node

enum GameState { MENU, TEAM_SELECT, TIPOFF, PLAYING, MADE_BASKET, HALFTIME, GAME_OVER }

const HALF_LENGTH        := 120.0
const SHOT_CLOCK_LENGTH  := 24.0
const OT_LENGTH          := 60.0
const MAX_HALVES         := 7    # 2 regular + 5 OT max

var state: GameState = GameState.MENU
var score  := [0, 0]   # [home, away]
var half   := 1
var game_clock  := HALF_LENGTH
var shot_clock  := SHOT_CLOCK_LENGTH
var possession  := 0   # 0 = home, 1 = away
var last_scored_team := -1

# Fast break state
const FAST_BREAK_DURATION := 5.0
var fast_break_team:  int   = -1   # which team is running the break
var fast_break_timer: float = 0.0

# Set by TeamSelect (or defaults used if skipping menu)
var match_config := {
	"home_team": "SEIRIN",
	"away_team": "TOUOU",
	"difficulty": 1,   # 0 Easy  1 Medium  2 Hard  3 Hotspot
	"mode": "vs_cpu",  # "vs_cpu" | "coop" | "vs_human"
}

signal state_changed(new_state: GameState)
signal score_updated(home: int, away: int)
signal possession_changed(team: int)
signal shot_clock_reset
signal shot_clock_violated
signal fire_changed(player: Player, active: bool)

func _process(delta: float) -> void:
	if state != GameState.PLAYING:
		return
	game_clock -= delta
	shot_clock -= delta
	if shot_clock <= 0.0:
		shot_clock = 0.0
		_shot_clock_violation()
	if game_clock <= 0.0:
		game_clock = 0.0
		_end_half()
	if fast_break_timer > 0.0:
		fast_break_timer -= delta
		if fast_break_timer <= 0.0:
			fast_break_team = -1

func change_state(new_state: GameState) -> void:
	state = new_state
	emit_signal("state_changed", new_state)

# scorer is the Player who made the shot (null = unknown)
func basket_made(scorer: Player, points: int) -> void:
	if scorer == null:
		return
	score[scorer.team] += points
	last_scored_team = scorer.team
	scorer.consecutive_makes += 1

	# Heating up at 2, on fire at 3+
	if scorer.consecutive_makes >= 3 and not scorer.on_fire:
		scorer.on_fire = true
		emit_signal("fire_changed", scorer, true)
	elif scorer.consecutive_makes == 2 and not scorer.on_fire:
		# "heating up" — fire_changed(active=false) + makes==2 disambiguates in Game.gd
		emit_signal("fire_changed", scorer, false)

	emit_signal("score_updated", score[0], score[1])
	change_state(GameState.MADE_BASKET)

func basket_missed(scorer: Player) -> void:
	if scorer == null:
		return
	var was_fire := scorer.on_fire
	scorer.consecutive_makes = 0
	scorer.on_fire = false
	if was_fire:
		emit_signal("fire_changed", scorer, false)

func extinguish_fire_for_team(team: int, all_players: Array[Player]) -> void:
	for p in all_players:
		if p.team == team and p.on_fire:
			p.on_fire = false
			p.consecutive_makes = 0
			emit_signal("fire_changed", p, false)

func trigger_fast_break(team: int) -> void:
	fast_break_team  = team
	fast_break_timer = FAST_BREAK_DURATION

func set_possession(team: int) -> void:
	possession = team
	shot_clock = SHOT_CLOCK_LENGTH
	emit_signal("possession_changed", team)
	emit_signal("shot_clock_reset")

func _shot_clock_violation() -> void:
	emit_signal("shot_clock_violated")
	set_possession(1 - possession)

func _end_half() -> void:
	if half < 2:
		half += 1
		game_clock = HALF_LENGTH
		change_state(GameState.HALFTIME)
	elif score[0] == score[1] and half < MAX_HALVES:
		# Overtime
		half += 1
		game_clock = OT_LENGTH
		change_state(GameState.HALFTIME)
	else:
		change_state(GameState.GAME_OVER)  # tied after 5 OT → end as tie

func reset_game() -> void:
	score = [0, 0]
	half = 1
	game_clock = HALF_LENGTH
	shot_clock = SHOT_CLOCK_LENGTH
	possession = 0
	last_scored_team = -1
	fast_break_team  = -1
	fast_break_timer = 0.0
