class_name Ball
extends RigidBody2D

@export_enum("1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15") var BallNumber: int

@export var textures: Array[Texture] = []

@export_group("8-Ball Physics")
@export var ball_bounce: float = 0.95
@export var ball_friction: float = 0.03
@export var ball_mass: float = 1.0
@export var felt_drag: float = 0.86
@export var felt_rolling_resistance: float = 120.0
@export var stop_threshold: float = 12.0
@export var max_speed: float = 5500.0
@export var speed_boost_multiplier: float = 1.015

@export_group("Bounce Back & Magnetism")
@export var magnetism_strength: float = 2.8
@export var magnetism_max_angle: float = 0.45

@export_group("Bounce Round (Fever)")
@export var fever_bounce_multiplier: float = 1.5
@export var fever_friction_scale: float = 0.7

var number: int = 0
var speedup: bool = false
var timer := Timer.new()

var fever_active: bool = false
var base_felt_drag: float = 0.0
var base_felt_rolling_resistance: float = 0.0

var post_contact_rail_bounces: int = 0
var has_bounced_off_rail: bool = false

func _ready() -> void:
	lock_rotation = true
	gravity_scale = 0.0
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	contact_monitor = true
	max_contacts_reported = 6

	base_felt_drag = felt_drag
	base_felt_rolling_resistance = felt_rolling_resistance

	physics_material_override = PhysicsMaterial.new()
	resetPhysics()

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

	timer.one_shot = true
	timer.timeout.connect(_on_timer_timeout)
	add_child(timer)

func reset_shot_tracking() -> void:
	post_contact_rail_bounces = 0
	has_bounced_off_rail = false

func setBallTexture(num: int) -> void:
	%Sprite.texture = textures[num]
	number = num
	if num != 0:
		add_to_group("gameBall", true)
	else:
		add_to_group("whiteBall", true)

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	var vel := state.linear_velocity

	if speedup and vel.length_squared() > 0.0:
		vel *= speed_boost_multiplier

	var speed := vel.length()
	if speed > max_speed:
		vel = vel.normalized() * max_speed
		speed = max_speed

	if number == 0 and has_bounced_off_rail and not Globals.cue_has_hit_ball:
		if Globals.is_underdog_active() and speed > 150.0:
			vel = apply_kinetic_magnetism(vel, state.step)
			speed = vel.length()

	if not state.sleeping:
		if speed < stop_threshold:
			state.linear_velocity = Vector2.ZERO
			state.sleeping = true
			return
		else:
			var new_speed := maxf(0.0, speed - felt_rolling_resistance * state.step)
			vel = vel.normalized() * new_speed

	state.linear_velocity = vel

func apply_kinetic_magnetism(vel: Vector2, delta: float) -> Vector2:
	var nearest_ball: Ball = null
	var nearest_dist := INF
	var move_dir := vel.normalized()

	for other in Globals.allBalls:
		if not is_instance_valid(other) or other == self or other.number == 0:
			continue
		var to_other := other.global_position - global_position
		var dist := to_other.length()
		if dist < 1.0:
			continue
		var angle := absf(move_dir.angle_to(to_other.normalized()))
		if angle <= magnetism_max_angle and dist < nearest_dist:
			nearest_dist = dist
			nearest_ball = other

	if nearest_ball != null:
		var desired_dir := (nearest_ball.global_position - global_position).normalized()
		var curved_dir := move_dir.slerp(desired_dir, clampf(magnetism_strength * delta, 0.0, 1.0))
		return curved_dir * vel.length()

	return vel

func _on_body_entered(body: Node) -> void:
	if not Globals.shootSoundPlayed:
		AudioService.create_audio(SoundEffect.SOUND_EFFECT_TYPE.SHOOT)
		Globals.shootSoundPlayed = true

	if body is Ball:
		if number == 0:
			Globals.cue_has_hit_ball = true
	else:
		has_bounced_off_rail = true
		Globals.register_rail_hit()
		if number == 0:
			if not Globals.cue_has_hit_ball:
				Globals.cue_rail_bounces_before_contact += 1
		else:
			if Globals.cue_has_hit_ball:
				post_contact_rail_bounces += 1

func makeVeryBouncy() -> void:
	physics_material_override.bounce = 1.0
	physics_material_override.friction = 0.01
	linear_damp = 0.1
	mass = 0.5

func resetPhysics() -> void:
	physics_material_override.bounce = ball_bounce
	physics_material_override.friction = ball_friction
	linear_damp = felt_drag
	mass = ball_mass

func set_fever_physics(active: bool) -> void:
	fever_active = active
	if not is_instance_valid(physics_material_override):
		return

	physics_material_override.bounce = ball_bounce * (fever_bounce_multiplier if fever_active else 1.0)

	if number == 0 and fever_active:
		linear_damp = base_felt_drag * fever_friction_scale
		felt_rolling_resistance = base_felt_rolling_resistance * fever_friction_scale
	else:
		linear_damp = base_felt_drag
		felt_rolling_resistance = base_felt_rolling_resistance

func setSpeedUp(seconds: float) -> void:
	timer.wait_time = seconds
	timer.start()
	speedup = true

func _on_timer_timeout() -> void:
	speedup = false
