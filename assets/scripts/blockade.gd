extends Sprite2D

@export var isLeft : bool

func _ready() -> void:
	if isLeft:
		$".".flip_h = true
		$Shadow.position = Vector2(32.75,49.0)
		pass
	else:
		$".".flip_h = false
		$Shadow.position = Vector2(-32.5,49.0)
		pass
	pass

func _process(_delta: float) -> void:
	pass
