extends Node

signal score_changed
signal score_awarded(world_pos: Vector2, amount: int, banked: bool, combo: int)

enum Players { PLAYER, BOT }

var turn: Players = Players.PLAYER
var allBalls: Array[Ball] = []
var allPockets: Array[Node2D] = []

var stage: int = 1
var stage_targets: Array[int] = [1500, 2500, 4000]

var player_score: int = 0
var bot_score: int = 0
var active_combo: int = 1

var base_pot_points: int = 100
var bank_shot_bonus: int = 300

var last_shooter: Players = Players.PLAYER
var pots_this_turn: int = 0

var cue_rail_bounces_before_contact: int = 0
var cue_has_hit_ball: bool = false
var scored_bank_shot_this_turn: bool = false
var scratched_this_turn: bool = false

var shootSoundPlayed: bool = false

var win_score: int = 2000

var golden_eight_points: int = 500
var bounce_round_pending: bool = false
var bounce_round: bool = false
var bounce_round_shooter: Players = Players.PLAYER
var rail_hits_this_shot: int = 0
var eight_ball_pending: bool = false

func is_fever_round() -> bool:
	return bounce_round

func register_rail_hit() -> void:
	rail_hits_this_shot += 1
	active_combo += 2 if bounce_round else 1

func arm_bounce_round(shooter: Players) -> void:
	bounce_round_pending = true
	bounce_round_shooter = shooter
	eight_ball_pending = true

func get_current_target_score() -> int:
	var idx := clampi(stage - 1, 0, stage_targets.size() - 1)
	return stage_targets[idx]

func reset_turn_tracking() -> void:
	cue_rail_bounces_before_contact = 0
	cue_has_hit_ball = false
	scored_bank_shot_this_turn = false
	scratched_this_turn = false
	pots_this_turn = 0
	rail_hits_this_shot = 0
	for ball in allBalls:
		if is_instance_valid(ball):
			ball.reset_shot_tracking()

func is_underdog_active() -> bool:
	return turn == Players.PLAYER and (bot_score - player_score) >= 500

func award_pot(world_pos: Vector2, banked: bool, ball_number: int = -1) -> int:
	var combo := active_combo
	var base := golden_eight_points if ball_number == 8 else base_pot_points
	var amount := (base + (bank_shot_bonus if banked else 0)) * combo

	if last_shooter == Players.PLAYER:
		player_score += amount
	else:
		bot_score += amount

	active_combo += 1
	pots_this_turn += 1

	if ball_number == 8:
		arm_bounce_round(last_shooter)

	score_changed.emit()
	score_awarded.emit(world_pos, amount, banked, combo)
	return amount
