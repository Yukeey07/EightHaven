extends Area2D

var interactedBall : Ball

@export var is_pocket : bool = false
@export var texture : Texture

func _ready() -> void:
	$Sprite.texture = texture
	$CanvasLayer/PocketHitBanner.hide()
	if is_pocket:
		Globals.allPockets.push_back(self)
		pass
	pass

func _process(_delta: float) -> void:
	pass

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("gameBall") and is_pocket:
		var ball := body as Ball
		var banked: bool = is_instance_valid(ball) and ball.has_bounced_off_rail
		Globals.award_pot(global_position, banked, ball.number if is_instance_valid(ball) else -1)

		$CanvasLayer/PocketHitBanner/Label.text = "Ball " + str(body.number) + " is Out!"
		var ball_index: int = Globals.allBalls.find(body)
		if ball_index >= 0:
			Globals.allBalls.remove_at(ball_index)
		body.queue_free()
		$CanvasLayer/PocketHitBanner.show()
		await get_tree().create_timer(2.5).timeout
		$CanvasLayer/PocketHitBanner.hide()

func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("gameBall"):
		pass
	pass
