extends Node3D

var completed := 0

func _ready() -> void:
	var bank := load("res://bank.tres") as MumblishVoiceBank
	var profile := bank.create_profile("slot-01",0)
	for node: MumblishPlayer in [MumblishPlayer.new(),MumblishPlayer3D.new()]:
		add_child(node)
		node.bank = bank
		node.finished.connect(func() -> void: completed += 1)
		if node.react("Startled",profile,0)!=OK:
			push_error(node.last_error)
	await get_tree().create_timer(1.5).timeout
	print("Host completions: ",completed)
	get_tree().quit(int(completed!=2))
