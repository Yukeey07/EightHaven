extends Node2D

const BALL = preload("uid://drnq53lohvym0")
const BOT = preload("res://assets/scenes/bot.tscn")
const BLOCKADE = preload("uid://0jfp5sv6yhj3")
const BOUNCE_PAD = preload("uid://bajf53tdbklkg")

@export var bounce_pad_amount: int = 3

@export_group("Ball Respawn")
@export var respawn_threshold: int = 3
@export var respawn_count: int = 6
@export var respawn_spacing: float = 130.0
@export var respawn_pop_speed: float = 260.0
@export var respawn_clearance: float = 190.0

const CENTER_SPOT := Vector2(0, 0)
const FOOT_SPOT := Vector2(0, -900)

var allBalls: Array = []
var allBouncePads: Array = []

var index = 1
var wait_for_stop = false
var is_bot_aiming = false
var game_over = false
var bot = null

var rng: RandomNumberGenerator

func _enter_tree() -> void:
	Globals.allPockets.clear()

func _ready() -> void:
	Globals.allBalls.clear()
	allBouncePads.clear()
	allBalls = Globals.allBalls
	Globals.turn = Globals.Players.PLAYER
	Globals.player_score = 0
	Globals.bot_score = 0
	Globals.active_combo = 1
	Globals.pots_this_turn = 0
	Globals.last_shooter = Globals.Players.PLAYER
	Globals.bounce_round = false
	Globals.bounce_round_pending = false
	Globals.eight_ball_pending = false
	Globals.shootSoundPlayed = false
	Globals.reset_turn_tracking()
	Globals.score_changed.emit()

	rng = RandomNumberGenerator.new()
	AudioService.create_audio(SoundEffect.SOUND_EFFECT_TYPE.BACKGROUND_MUSIC_1)
	spawnBalls()
	spawnBot()

	$Queue.shot_taken.connect(_on_queue_shot_taken)
	bot.bot_shot_taken.connect(_on_bot_shot_taken)
	Globals.score_awarded.connect(_on_score_awarded)

	var white := get_white_ball()
	if is_instance_valid(white):
		$Queue.activate(white)

func _process(_delta: float) -> void:
	if game_over:
		return

	if Globals.player_score >= Globals.win_score:
		_end_game(true)
		return
	if Globals.bot_score >= Globals.win_score:
		_end_game(false)
		return

	if Globals.allBalls.size() == 0:
		_end_game(true)
		return

	if not wait_for_stop and not is_bot_aiming and Globals.turn == Globals.Players.BOT:
		var white := get_white_ball()
		if not is_instance_valid(white):
			return
		is_bot_aiming = true
		bot.botShoot($Queue)

func get_white_ball() -> Ball:
	for b in Globals.allBalls:
		if is_instance_valid(b) and b.number == 0:
			return b
	return null

func ballsMoving() -> bool:
	for i: Ball in allBalls:
		if is_instance_valid(i) and not is_ball_stopped(i):
			return true
	return false

func is_ball_stopped(ball: Ball) -> bool:
	if not is_instance_valid(ball):
		return true

	return ball.sleeping or ball.linear_velocity.length() < ball.stop_threshold

func spawnBalls() -> void:
	var target_pos: Vector2 = Vector2(0, -805)
	var ball = BALL.instantiate()
	allBalls.push_back(ball)
	ball.setBallTexture(0)
	ball.position = target_pos + Vector2(0, 1725)
	add_child(ball)
	for i in 5:
		spawnBallRow(target_pos, i + 1)
		target_pos += Vector2(62.5, -115)
	index = 1

func spawnBallRow(startPos: Vector2, length: int) -> void:
	for i in length:
		var ball = BALL.instantiate()
		allBalls.push_back(ball)
		ball.setBallTexture(index)
		index += 1
		ball.position = startPos
		add_child(ball)
		startPos += Vector2(-125, 0)

func spawnBot() -> void:
	bot = BOT.instantiate()
	add_child(bot)

func count_numbered_balls() -> int:
	var n := 0
	for b in Globals.allBalls:
		if is_instance_valid(b) and b.number >= 1:
			n += 1
	return n

func is_drop_spot_clear(pos: Vector2) -> bool:
	for b in Globals.allBalls:
		if is_instance_valid(b) and b.global_position.distance_to(pos) < respawn_clearance:
			return false
	return true

func find_drop_spot() -> Vector2:
	var spot := CENTER_SPOT
	for _i in 12:
		if is_drop_spot_clear(spot):
			break
		spot = spot.lerp(FOOT_SPOT, 0.15)
	return spot

func pick_fresh_numbers(how_many: int) -> Array:
	var taken := {}
	for b in Globals.allBalls:
		if is_instance_valid(b):
			taken[b.number] = true
	var pool: Array = []
	for n in range(1, 16):
		if n != 8 and not taken.has(n):
			pool.append(n)
	pool.shuffle()
	if pool.size() > how_many:
		pool.resize(how_many)
	return pool

func drop_ball(number: int, pos: Vector2, origin: Vector2, pop_speed: float) -> void:
	var ball: Ball = BALL.instantiate()
	allBalls.push_back(ball)
	ball.setBallTexture(number)
	ball.position = pos
	add_child(ball)
	ball.set_fever_physics(Globals.bounce_round)
	if pop_speed > 0.0:
		var away: Vector2 = pos - origin
		if away.length_squared() < 1.0:
			away = Vector2.UP
		ball.linear_velocity = away.normalized() * pop_speed

func drop_fresh_triangle(origin: Vector2) -> bool:
	var numbers := pick_fresh_numbers(respawn_count)
	if numbers.is_empty():
		return false
	var n := 0
	for row in 3:
		var row_start := origin + Vector2(row * respawn_spacing * 0.5, -row * respawn_spacing * 0.866)
		for i in row + 1:
			if n >= numbers.size():
				break
			drop_ball(numbers[n], row_start + Vector2(-i * respawn_spacing, 0), origin, respawn_pop_speed)
			n += 1
	return true

func respawn_if_needed() -> bool:
	var dropped := false

	if Globals.eight_ball_pending and not Globals.is_fever_round():
		drop_ball(8, find_drop_spot(), CENTER_SPOT, 0.0)
		Globals.eight_ball_pending = false
		dropped = true

	if count_numbered_balls() < respawn_threshold:
		if drop_fresh_triangle(find_drop_spot()):
			dropped = true

	return dropped

func set_fever_physics(active: bool) -> void:
	for ball: Ball in Globals.allBalls:
		if is_instance_valid(ball):
			ball.set_fever_physics(active)

func begin_bounce_round() -> void:
	Globals.bounce_round_pending = false
	Globals.bounce_round = true
	set_fever_physics(true)
	_show_bounce_banner()

func end_bounce_round() -> void:
	if not Globals.bounce_round:
		return
	Globals.bounce_round = false
	set_fever_physics(false)

func _show_bounce_banner() -> void:
	var label := Label.new()
	label.text = "BOUNCE ROUND!"
	label.add_theme_font_size_override("font_size", 76)
	label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 8)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(700, 96)
	label.position = Vector2(100, 300)

	var layer := CanvasLayer.new()
	layer.layer = 10
	layer.add_child(label)
	add_child(layer)

	var tween := create_tween()
	tween.tween_interval(1.2)
	tween.tween_property(label, "modulate:a", 0.0, 0.6)
	tween.tween_callback(layer.queue_free)

func _on_win_start_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func _end_game(player_won: bool) -> void:
	if game_over:
		return
	game_over = true
	$Queue.deactivate()
	$Win/Label.text = "YOU WON!" if player_won else "BOT WINS!"
	$Win.show()
	get_tree().paused = true

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_game"):
		toggle_pause(!Globals.isMenu)

	if event.is_action_pressed("restart_game"):
		get_tree().paused = false
		get_tree().change_scene_to_file("res://assets/scenes/main_menu.tscn")
		return

func _physics_process(_delta: float) -> void:
	if wait_for_stop:
		Globals.allBalls = Globals.allBalls.filter(func(b): return is_instance_valid(b))
		allBalls = Globals.allBalls

		for ball: Ball in allBalls:
			if not is_ball_stopped(ball):
				return

		wait_for_stop = false
		if Globals.bounce_round_pending:
			begin_bounce_round()
		else:
			end_bounce_round()
		if respawn_if_needed():
			wait_for_stop = true
			return
		if Globals.pots_this_turn > 0:
			Globals.turn = Globals.last_shooter
		else:
			Globals.active_combo = 1
		var white := get_white_ball()
		if is_instance_valid(white) and Globals.turn == Globals.Players.PLAYER:
			$Queue.activate(white)

func _on_queue_shot_taken() -> void:
	$Queue.deactivate()
	Globals.last_shooter = Globals.Players.PLAYER
	Globals.reset_turn_tracking()
	Globals.turn = Globals.Players.BOT
	Globals.shootSoundPlayed = false
	wait_for_stop = true

func _on_bot_shot_taken() -> void:
	is_bot_aiming = false
	Globals.last_shooter = Globals.Players.BOT
	Globals.reset_turn_tracking()
	Globals.shootSoundPlayed = false
	wait_for_stop = true

func _on_score_awarded(world_pos: Vector2, amount: int, banked: bool, combo: int) -> void:
	var screen_pos: Vector2 = get_viewport().get_canvas_transform() * world_pos
	_spawn_score_popup(screen_pos, amount, banked, combo)

func _spawn_score_popup(screen_pos: Vector2, amount: int, banked: bool, combo: int) -> void:
	var label := Label.new()
	label.text = "+%d" % amount
	if banked:
		label.text += "  BANK!"
	if combo > 1:
		label.text += "  x%d" % combo

	label.add_theme_font_size_override("font_size", 52)
	label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2) if banked else Color(1, 1, 1))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 8)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(460, 90)
	label.pivot_offset = label.size * 0.5
	label.position = screen_pos - label.size * 0.5
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$GameOverlay.add_child(label)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 120.0, 1.0) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.5).set_delay(0.5)
	tween.finished.connect(label.queue_free)

func _on_pause_pressed() -> void:
	toggle_pause(true)

func _on_resume_pressed() -> void:
	toggle_pause(false)

func toggle_pause(pause: bool) -> void:
	Globals.isMenu = pause
	$GameOverlay/Gradient.visible = pause
	get_tree().paused = pause
	$GameOverlay/Controls/BottomControls/Pause.visible = !pause
	$GameOverlay/Controls/BottomControls/Resume.visible = pause
	$GameOverlay/Controls/BottomControls/Settings.visible = pause
	$GameOverlay/Controls/BottomControls/Quit.visible = pause

func _on_restart_pressed() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://assets/scenes/game_scene.tscn")

func _on_quit_pressed() -> void:
	get_tree().quit()

func _on_settings_pressed() -> void:
	pass

## hello if anyone reads this ":)".
