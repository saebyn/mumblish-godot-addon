@tool
class_name MumblishPlayer3D
extends MumblishPlayer

func _make_output() -> Node:
	return AudioStreamPlayer3D.new()
