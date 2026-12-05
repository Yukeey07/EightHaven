class_name CueStick
extends Node2D

signal shot_taken

@export var normal_drag_distance: float = 500.0
@export var max_power_multiplier: float = 1.5
@export var hover_radius: float = 450.0
@export var cue_tip_gap: float = 10.0
@export var rest_cue_gap: float = 100.0
@export var power_multiplier: float = 7.0
@export var cue_z_index: int = 1

@export_group("Aim Line & Bounce Preview")
@export var ball_radius: float = 64.0
@export var max_bounces: int = 2
@export var fever_max_bounces: int = 4
@export var max_line_length: float = 6000.0
@export var target_preview_length: float = 320.0

const REST_DIR := Vector2.UP

@export_group("Dot Styling & Fade")
@export var dot_spacing: float = 32.0
@export var dot_radius: float = 7.0
@export var min_dot_scale: float = 0.35
@export_range(0.0, 1.0) var fade_start_ratio: float = 0.3
@export var dot_color: Color = Color(1.0, 1.0, 1.0, 0.9)
@export var bank_ready_dot_color: Color = Color(0.25, 0.95, 0.85, 0.95)
@export var overdrive_dot_color: Color = Color(1.0, 0.45, 0.25, 0.95)
@export var magnetism_dot_color: Color = Color(0.75, 0.4, 1.0, 0.95)
@export var target_dot_color: Color = Color(1.0, 0.85, 0.2, 0.9)
@export var ghost_color: Color = Color(1.0, 1.0, 1.0, 0.45)

@export_group("Aiming Feel")
@export var aim_smoothing: float = 10.0
@export var min_aim_lever: float = 150.0
@export var min_preview_power: float = 1.0

var white_ball: Ball = null
var is_active: bool = false
var is_dragging: bool = false
var drag_start_pos: Vector2 = Vector2.ZERO
var drag_offset: Vector2 = Vector2.ZERO
var current_dot_color: Color = dot_color
var has_bank_bounce: bool = false

var target_dir: Vector2 = Vector2.ZERO
var display_dir: Vector2 = Vector2.ZERO
var target_power: float = 0.35
var aim_shown: bool = false
var preview_dir: Vector2 = Vector2.INF
var preview_power: float = -1.0

var cast_shape := CircleShape2D.new()
var path_points: PackedVector2Array = PackedVector2Array()
var ghost_pos: Vector2 = Vector2.INF
var target_line_start: Vector2 = Vector2.INF
var target_line_end: Vector2 = Vector2.INF

func _ready() -> void:
	z_index = cue_z_index
	cast_shape.radius = ball_radius
	current_dot_color = dot_color
	hide()

func get_max_drag_distance() -> float:
	return normal_drag_distance * max_power_multiplier

func is_underdog_enabled() -> bool:
	return Globals.has_method("is_underdog_active") and Globals.is_underdog_active()

func activate(ball: Ball) -> void:
	white_ball = ball
	is_active = true
	is_dragging = false
	aim_shown = false
	display_dir = Vector2.ZERO
	clear_preview()
	check_hover_visibility(get_global_mouse_position())

func deactivate() -> void:
	is_active = false
	is_dragging = false
	aim_shown = false
	hide()
	clear_preview()

func clear_preview() -> void:
	path_points.clear()
	ghost_pos = Vector2.INF
	target_line_start = Vector2.INF
	target_line_end = Vector2.INF
	has_bank_bounce = false
	current_dot_color = dot_color
	preview_dir = Vector2.INF
	preview_power = -1.0
	queue_redraw()

func check_hover_visibility(global_mouse_pos: Vector2) -> void:
	if not is_instance_valid(white_ball):
		aim_shown = false
		hide()
		clear_preview()
		return

	if white_ball.global_position.distance_to(global_mouse_pos) < hover_radius:
		aim_shown = true
		show()
		rest_pose()
	else:
		aim_shown = false
		hide()
		clear_preview()

func rest_pose() -> void:
	target_dir = REST_DIR
	target_power = 0.0

func aim_in_direction(ball: Ball, shot_impulse: Vector2, max_bot_power: float = 5250.0) -> void:
	if not is_instance_valid(ball) or shot_impulse == Vector2.ZERO:
		return
	var normal_power := max_bot_power / maxf(1.0, max_power_multiplier)
	var power_ratio := clampf(shot_impulse.length() / maxf(1.0, normal_power), 0.0, max_power_multiplier)
	set_aim_pose(ball, shot_impulse.normalized(), power_ratio)

func _process(delta: float) -> void:
	if not is_active or not aim_shown or not is_instance_valid(white_ball):
		return
	if target_dir == Vector2.ZERO:
		return

	if display_dir == Vector2.ZERO:
		display_dir = target_dir
	elif aim_smoothing > 0.0:
		display_dir = display_dir.slerp(target_dir, 1.0 - exp(-aim_smoothing * delta))
	else:
		display_dir = target_dir

	pose_cue(display_dir, target_power)

	if not is_dragging:
		if preview_dir != Vector2.INF:
			clear_preview()
		return

	var shown_power := maxf(target_power, min_preview_power)
	if preview_dir == Vector2.INF \
	or target_dir.distance_to(preview_dir) > 0.0005 \
	or absf(shown_power - preview_power) > 0.001:
		preview_dir = target_dir
		preview_power = shown_power
		update_aim_preview(target_dir, shown_power)
		update_line_color(shown_power)

func get_cue_half_length() -> float:
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite != null and sprite.texture != null:
		return sprite.texture.get_size().y * absf(sprite.scale.y) * 0.5
	return 625.0

func pose_cue(dir: Vector2, power_ratio: float) -> void:
	var simulated_drag := power_ratio * normal_drag_distance
	var tip_offset := cast_shape.radius + get_cue_half_length() + cue_tip_gap
	tip_offset += rest_cue_gap * (1.0 - clampf(power_ratio, 0.0, 1.0))
	global_position = white_ball.global_position - dir * (tip_offset + simulated_drag * 0.4)
	look_at(white_ball.global_position)
	rotation_degrees += 90
	show()

func _unhandled_input(event: InputEvent) -> void:
	if not is_active or not is_instance_valid(white_ball):
		return

	if event is InputEventMouseMotion:
		var global_mouse_pos: Vector2 = get_global_mouse_position()

		if not is_dragging:
			check_hover_visibility(global_mouse_pos)
		else:
			drag_offset = (drag_start_pos - global_mouse_pos).limit_length(get_max_drag_distance())
			aim_shown = true
			aim_at(global_mouse_pos)
			target_power = drag_offset.length() / normal_drag_distance

	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var global_mouse_pos: Vector2 = get_global_mouse_position()
			if white_ball.global_position.distance_to(global_mouse_pos) < hover_radius:
				is_dragging = true
				drag_start_pos = global_mouse_pos
				drag_offset = Vector2.ZERO
		elif is_dragging:
			shoot()

func aim_at(mouse_pos: Vector2) -> void:
	var away: Vector2 = white_ball.global_position - mouse_pos
	if away.length() >= min_aim_lever:
		target_dir = away.normalized()

func set_aim_pose(ball: Ball, shot_dir: Vector2, power_ratio: float) -> void:
	if not is_instance_valid(ball) or shot_dir == Vector2.ZERO:
		return
	white_ball = ball
	is_active = false
	aim_shown = false
	show()

	var dir := shot_dir.normalized()
	pose_cue(dir, power_ratio)
	update_aim_preview(dir, power_ratio)
	update_line_color(power_ratio)

func update_line_color(power_ratio: float) -> void:
	var base := bank_ready_dot_color if has_bank_bounce else dot_color
	if has_bank_bounce and is_underdog_enabled():
		base = magnetism_dot_color

	var overdrive_t := clampf((power_ratio - 1.0) / maxf(0.001, max_power_multiplier - 1.0), 0.0, 1.0)
	current_dot_color = base.lerp(overdrive_dot_color, overdrive_t)

func update_aim_preview(direction: Vector2, power_ratio: float) -> void:
	if not is_instance_valid(white_ball):
		return

	cast_shape.radius = get_ball_radius()

	var space_state := white_ball.get_world_2d().direct_space_state
	var current_dir := direction.normalized()
	var current_pos := white_ball.global_position + current_dir * cast_shape.radius
	var speed := shot_speed(power_ratio)
	var budget := max_line_length

	path_points.clear()
	path_points.append(current_pos)

	ghost_pos = Vector2.INF
	target_line_start = Vector2.INF
	target_line_end = Vector2.INF
	has_bank_bounce = false

	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = cast_shape
	query.collision_mask = white_ball.collision_mask
	query.exclude = [white_ball.get_rid()]

	var rail_bounces := 0
	var hit_ball_already := false

	for bounce_idx in get_max_bounces() + 1:
		if speed <= get_stop_threshold() or budget <= 1.0:
			break

		if rail_bounces >= 1 and not hit_ball_already and is_underdog_enabled():
			current_dir = get_magnetized_direction(current_pos, current_dir)

		var dist_to_hit := INF
		query.transform = Transform2D(0.0, current_pos)
		query.motion = current_dir * budget
		var safe_fraction: float = space_state.cast_motion(query)[0]

		if safe_fraction < 1.0:
			dist_to_hit = budget * safe_fraction
			var step := budget / 256.0
			if safe_fraction > 0.0 and step > 0.01:
				query.transform = Transform2D(0.0, current_pos + current_dir * dist_to_hit)
				query.motion = current_dir * step
				var refine_result := space_state.cast_motion(query)
				if refine_result[0] >= 1.0:
					dist_to_hit += step
				else:
					dist_to_hit += step * refine_result[0]

		var roll := simulate_roll(speed, minf(dist_to_hit, budget))
		var segment_len: float = roll.x
		var end_pos := current_pos + current_dir * segment_len
		path_points.append(end_pos)
		budget -= segment_len

		if segment_len < dist_to_hit - 0.5:
			break

		var probe_pos := current_pos + current_dir * (dist_to_hit + 2.0)
		query.transform = Transform2D(0.0, probe_pos)
		query.motion = Vector2.ZERO
		var rest_info := space_state.get_rest_info(query)

		if rest_info.is_empty():
			break

		var normal: Vector2 = rest_info.normal
		var collider := instance_from_id(rest_info.collider_id)
		var speed_at_hit: float = roll.y

		if collider is Ball:
			hit_ball_already = true
			if rail_bounces >= 1:
				has_bank_bounce = true

			ghost_pos = end_pos
			var target_dir := -normal.normalized()
			target_line_start = collider.global_position
			target_line_end = collider.global_position + target_dir * clampf(budget * 0.45, 110.0, target_preview_length)

			var v_vec := current_dir * speed_at_hit
			var vn := v_vec.dot(normal)
			var vt_vec := v_vec - normal * vn
			var cue_after := vt_vec + normal * (vn * (1.0 - get_restitution()) * 0.5)
			speed = cue_after.length()
			if speed <= get_stop_threshold():
				break
			current_dir = cue_after.normalized()
		else:
			if not hit_ball_already:
				rail_bounces += 1
				has_bank_bounce = true
			if bounce_idx == 0:
				ghost_pos = end_pos
			current_dir = current_dir.bounce(normal).normalized()
			speed = speed_at_hit * get_restitution()

		current_pos = end_pos + normal * 2.0

	queue_redraw()

func shot_speed(power_ratio: float) -> float:
	return clampf(power_ratio, 0.0, max_power_multiplier) * normal_drag_distance * power_multiplier

func simulate_roll(entry_speed: float, max_dist: float) -> Vector2:
	if not is_instance_valid(white_ball):
		return Vector2(max_dist, entry_speed)

	var dt := 1.0 / 60.0
	var damp_factor := 1.0 - get_effective_damp() * dt
	var roll_per_step := white_ball.felt_rolling_resistance * dt
	var stop_thr := white_ball.stop_threshold
	var speed := minf(entry_speed, white_ball.max_speed)
	var dist := 0.0
	var steps := 0

	while steps < 600 and dist < max_dist:
		speed = maxf(0.0, speed * damp_factor - roll_per_step)
		if speed <= stop_thr:
			break
		var step_dist := speed * dt
		if dist + step_dist >= max_dist:
			dist = max_dist
			break
		dist += step_dist
		steps += 1

	return Vector2(dist, speed)

func get_effective_damp() -> float:
	var body_damp := 0.0
	if is_instance_valid(white_ball):
		body_damp = white_ball.linear_damp
	return body_damp + float(ProjectSettings.get_setting("physics/2d/default_linear_damp", 0.1))

func is_fever_round_active() -> bool:
	return Globals.has_method("is_fever_round") and Globals.is_fever_round()

func get_max_bounces() -> int:
	return fever_max_bounces if is_fever_round_active() else max_bounces

func get_restitution() -> float:
	if is_instance_valid(white_ball) and is_instance_valid(white_ball.physics_material_override):
		return white_ball.physics_material_override.bounce
	return 0.95

func get_stop_threshold() -> float:
	if is_instance_valid(white_ball):
		return white_ball.stop_threshold
	return 12.0

func get_magnetized_direction(from_pos: Vector2, move_dir: Vector2) -> Vector2:
	var nearest_ball: Ball = null
	var nearest_dist := INF
	var max_angle: float = white_ball.get("magnetism_max_angle") if white_ball.get("magnetism_max_angle") != null else 0.45

	for other in Globals.allBalls:
		if not is_instance_valid(other) or other == white_ball or other.number == 0:
			continue
		var to_other := other.global_position - from_pos
		var dist := to_other.length()
		if dist < 1.0:
			continue
		var angle := absf(move_dir.angle_to(to_other.normalized()))
		if angle <= max_angle and dist < nearest_dist:
			nearest_dist = dist
			nearest_ball = other

	if nearest_ball != null:
		var desired_dir := (nearest_ball.global_position - from_pos).normalized()
		return move_dir.slerp(desired_dir, 0.35).normalized()

	return move_dir

func get_ball_radius() -> float:
	if is_instance_valid(white_ball):
		var cs := white_ball.get_node_or_null("CollisionShape2D")
		if cs != null and cs.shape is CircleShape2D:
			return (cs.shape as CircleShape2D).radius
	return ball_radius

func _draw() -> void:
	if path_points.size() >= 2:
		draw_dotted_polyline(path_points, dot_spacing, dot_radius, current_dot_color)

	if ghost_pos != Vector2.INF:
		draw_arc(to_local(ghost_pos), get_ball_radius(), 0.0, TAU, 36, ghost_color, 4.0)

	if target_line_start != Vector2.INF and target_line_end != Vector2.INF:
		var target_pts := PackedVector2Array([target_line_start, target_line_end])
		draw_dotted_polyline(target_pts, dot_spacing * 0.85, dot_radius * 0.9, target_dot_color)

func draw_dotted_polyline(global_pts: PackedVector2Array, spacing: float, base_radius: float, base_color: Color) -> void:
	var total_length := 0.0
	for i in global_pts.size() - 1:
		total_length += global_pts[i].distance_to(global_pts[i + 1])

	if total_length <= 0.001:
		return

	var dist_until_next_dot := spacing * 0.5
	var walked_total := 0.0

	for i in global_pts.size() - 1:
		var p1 := to_local(global_pts[i])
		var p2 := to_local(global_pts[i + 1])
		var seg_vec := p2 - p1
		var seg_len := seg_vec.length()
		if seg_len <= 0.001:
			continue

		var seg_dir := seg_vec / seg_len
		var walked_seg := dist_until_next_dot

		while walked_seg <= seg_len:
			var progress := clampf((walked_total + walked_seg) / total_length, 0.0, 1.0)
			var fade_t := clampf((progress - fade_start_ratio) / maxf(0.001, 1.0 - fade_start_ratio), 0.0, 1.0)

			var faded_color := base_color
			faded_color.a = lerpf(base_color.a, 0.0, fade_t)
			var scaled_radius := lerpf(base_radius, base_radius * min_dot_scale, fade_t)

			draw_circle(p1 + seg_dir * walked_seg, scaled_radius, faded_color)
			walked_seg += spacing

		walked_total += seg_len
		dist_until_next_dot = walked_seg - seg_len

func shoot() -> void:
	is_dragging = false
	if drag_offset.length() > 10.0:
		var dir := target_dir
		if dir == Vector2.ZERO:
			dir = display_dir
		if dir == Vector2.ZERO:
			dir = drag_offset.normalized()

		white_ball.sleeping = false
		var speed := target_power * normal_drag_distance * power_multiplier
		white_ball.linear_velocity = dir * speed / maxf(0.001, white_ball.mass)
		deactivate()
		shot_taken.emit()
	else:
		check_hover_visibility(get_global_mouse_position())
