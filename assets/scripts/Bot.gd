extends Node

signal bot_shot_taken

@export var ball_diameter: float = 128.0
@export var min_shot_power: float = 1200.0
@export var max_shot_power: float = 5250.0
@export var distance_power_scale: float = 1.65
@export var max_cut_dot: float = 0.25

@export_group("Thinking & Charge Animation")
@export var think_delay: float = 0.7
@export var scan_duration: float = 0.65
@export var lock_duration: float = 0.35
@export var charge_duration: float = 0.75
@export var pre_fire_pause: float = 0.2

var gameBall: Ball
var meaningfulBalls: Array[Ball] = []

func botShoot(cue_stick: CueStick) -> void:
	var max_allowed_power := max_shot_power
	var normal_power := max_shot_power / 1.5
	if is_instance_valid(cue_stick):
		max_allowed_power = cue_stick.get_max_drag_distance() * cue_stick.power_multiplier
		normal_power = cue_stick.normal_drag_distance * cue_stick.power_multiplier

	var bestShot := findBestShot(max_allowed_power)
	if bestShot != Vector2.ZERO and is_instance_valid(gameBall):
		if think_delay > 0.0:
			await get_tree().create_timer(think_delay).timeout

		if is_instance_valid(cue_stick):
			await animate_bot_thinking(cue_stick, bestShot, normal_power)

		if is_instance_valid(cue_stick):
			cue_stick.deactivate()
		if is_instance_valid(gameBall):
			shoot(bestShot)

	Globals.turn = Globals.Players.PLAYER
	bot_shot_taken.emit()

func animate_bot_thinking(cue_stick: CueStick, best_shot: Vector2, normal_power: float) -> void:
	var target_dir := best_shot.normalized()
	var target_power_ratio := clampf(best_shot.length() / maxf(1.0, normal_power), 0.25, 1.5)

	var decoy_dir := target_dir.rotated(randf_range(-0.65, 0.65))
	if meaningfulBalls.size() > 1:
		var random_ball: Ball = meaningfulBalls.pick_random()
		if is_instance_valid(random_ball):
			var to_random := random_ball.global_position - gameBall.global_position
			if to_random.length_squared() > 1.0:
				decoy_dir = to_random.normalized()

	var start_dir := decoy_dir.rotated(randf_range(-0.35, 0.35))
	cue_stick.set_aim_pose(gameBall, start_dir, 0.2)

	var tween := create_tween()

	tween.tween_method(func(t: float):
		if is_instance_valid(gameBall) and is_instance_valid(cue_stick):
			var dir := start_dir.slerp(decoy_dir, t)
			cue_stick.set_aim_pose(gameBall, dir, 0.25)
	, 0.0, 1.0, scan_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	tween.tween_method(func(t: float):
		if is_instance_valid(gameBall) and is_instance_valid(cue_stick):
			var dir := decoy_dir.slerp(target_dir, t)
			cue_stick.set_aim_pose(gameBall, dir, 0.25)
	, 0.0, 1.0, lock_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	tween.tween_method(func(t: float):
		if is_instance_valid(gameBall) and is_instance_valid(cue_stick):
			var ratio := lerpf(0.25, target_power_ratio, t)
			cue_stick.set_aim_pose(gameBall, target_dir, ratio)
	, 0.0, 1.0, charge_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)

	tween.tween_interval(pre_fire_pause)

	await tween.finished

func findWhiteBall() -> Ball:
	for ball in Globals.allBalls:
		if is_instance_valid(ball) and ball.number == 0:
			return ball
	return null

func findBestShot(max_allowed_power: float = max_shot_power) -> Vector2:
	meaningfulBalls.clear()

	gameBall = findWhiteBall()
	if not is_instance_valid(gameBall):
		return Vector2.ZERO

	getAllMeaningfulBalls()
	if meaningfulBalls.is_empty():
		return Vector2.ZERO

	var best_shot_vector := Vector2.ZERO
	var best_score := INF

	for target in meaningfulBalls:
		if not is_instance_valid(target):
			continue

		for pocket in Globals.allPockets:
			if not is_instance_valid(pocket):
				continue

			var to_pocket: Vector2 = pocket.global_position - target.global_position
			var dist_to_pocket := to_pocket.length()
			if dist_to_pocket == 0.0:
				continue
			var dir_to_pocket := to_pocket / dist_to_pocket

			var ghost_pos: Vector2 = target.global_position - (dir_to_pocket * ball_diameter)
			var to_ghost: Vector2 = ghost_pos - gameBall.global_position
			var dist_to_ghost := to_ghost.length()
			if dist_to_ghost == 0.0:
				continue
			var dir_to_ghost := to_ghost / dist_to_ghost

			var alignment := dir_to_ghost.dot(dir_to_pocket)
			if alignment < max_cut_dot:
				continue

			var blocked_penalty := 0.0
			if isPathBlocked(gameBall.global_position, ghost_pos, [gameBall, target]) \
			or isPathBlocked(target.global_position, pocket.global_position, [gameBall, target]):
				blocked_penalty = 5000.0

			var score := (dist_to_ghost + dist_to_pocket) / alignment + blocked_penalty
			if score < best_score:
				best_score = score
				var total_dist := dist_to_ghost + dist_to_pocket
				var power := clampf(total_dist * distance_power_scale, min_shot_power, max_allowed_power)
				best_shot_vector = dir_to_ghost * power

	if best_shot_vector == Vector2.ZERO:
		var fallback_target := meaningfulBalls[0]
		var to_fallback := fallback_target.global_position - gameBall.global_position
		if to_fallback.length_squared() > 0.001:
			var power := clampf(to_fallback.length() * distance_power_scale, min_shot_power, max_allowed_power)
			best_shot_vector = to_fallback.normalized() * power
		else:
			best_shot_vector = Vector2.UP * min_shot_power

	return best_shot_vector

func getAllMeaningfulBalls() -> void:
	for ball in Globals.allBalls:
		if not is_instance_valid(ball):
			continue
		if ball.number >= 1:
			meaningfulBalls.push_back(ball)

func isPathBlocked(from: Vector2, to: Vector2, ignore: Array) -> bool:
	var space_state := gameBall.get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(from, to)
	query.exclude = ignore.map(func(node): return node.get_rid())
	var result := space_state.intersect_ray(query)
	return not result.is_empty()

func shoot(impulse: Vector2) -> void:
	if is_instance_valid(gameBall):
		gameBall.sleeping = false
		gameBall.linear_velocity = impulse / maxf(0.001, gameBall.mass)
