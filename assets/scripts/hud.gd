extends Control

@onready var player_label: Label = $PlayerScore
@onready var bot_label: Label = $BotScore
@onready var target_label: Label = $TargetLabel

func _ready() -> void:
	if not Globals.score_changed.is_connected(refresh):
		Globals.score_changed.connect(refresh)
	refresh()

func refresh() -> void:
	player_label.text = "PLAYER  %d" % Globals.player_score
	bot_label.text = "BOT  %d" % Globals.bot_score
	target_label.text = "FIRST TO %d" % Globals.win_score
