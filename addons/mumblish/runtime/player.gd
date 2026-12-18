@tool
class_name MumblishPlayer
extends Node3D

signal started
signal finished

@export var bank: MumblishVoiceBank
@export var bus: StringName = &"Master":
	set(value):
		bus = value
		if _output:
			_output.bus = bus
@export_range(-80,24,0.5,"suffix:dB") var volume_db := 0.0:
	set(value):
		volume_db = value
		if _output and _fade <= 0:
			_output.volume_db = value

var current_score: MumblishScore
var last_error := ""
var _output: Variant
var _fade := 0.0
var _pending: Take
var _active: Take
var _job: Take
var _task := -1

class Take:
	var score: MumblishScore
	var delivery: Dictionary
	var data: Dictionary
	var bytes: PackedByteArray
	var cancelled := Semaphore.new()

	func render() -> void:
		var pcm := MumblishRenderer.render(score,delivery,data,cancelled)
		if not cancelled.try_wait():
			bytes = MumblishRenderer.quantize(pcm)

func _make_output() -> Node:
	return AudioStreamPlayer.new()

func _ready() -> void:
	_output = _make_output()
	add_child(_output, false, INTERNAL_MODE_BACK)
	_output.bus = bus
	_output.volume_db = volume_db
	_output.finished.connect(_completed)

func speak(text: String, profile: MumblishVoiceProfile, take_seed: int = 0,
		mood: String = "Calm", intensity: float = 80, ms: float = 48, pause_ms: float = 135) -> Error:
	if not _valid(profile):
		return ERR_INVALID_PARAMETER
	if not mood in MumblishScore.MOODS or ms <= 0 or pause_ms < 0:
		last_error = "Choose a known mood, positive reveal interval and nonnegative pause."
		return ERR_INVALID_PARAMETER
	return _queue(MumblishScore.dialogue(text,profile.delivery,take_seed,mood,intensity,ms,pause_ms),profile)

func react(reaction: StringName, profile: MumblishVoiceProfile, take_seed: int = 0, intensity: float = 80) -> Error:
	if not _valid(profile):
		return ERR_INVALID_PARAMETER
	if not bank.reactions.has(reaction):
		last_error = "Unknown reaction '%s'." % reaction
		return ERR_INVALID_PARAMETER
	var gesture: MumblishReaction = bank.reactions[reaction]
	for b in gesture.beats:
		if not b.get("v") in MumblishVoiceBank.VOWELS:
			last_error = "Unknown vowel in '%s'." % reaction
			return ERR_INVALID_PARAMETER
	return _queue(MumblishScore.reaction(gesture,profile.delivery,take_seed,intensity),profile)

func _valid(profile: MumblishVoiceProfile) -> bool:
	last_error = bank.validate(profile) if bank else "Assign a baked bank."
	if not is_inside_tree():
		last_error = "Add the player to the scene before playback."
	return last_error.is_empty()

func _queue(score: MumblishScore, profile: MumblishVoiceProfile) -> Error:
	if score.duration > 120:
		last_error = "Split the dialogue into takes shorter than 120 seconds."
		return ERR_INVALID_PARAMETER
	stop()
	_pending = Take.new()
	_pending.score = score
	_pending.delivery = profile.delivery.duplicate()
	_pending.data = bank.samples_for(profile.slot_id)
	_active = _pending
	_launch()
	return OK

func _launch() -> void:
	if _pending and _task == -1:
		_job = _pending
		_pending = null
		_task = WorkerThreadPool.add_task(_job.render)

func stop() -> void:
	if _active and _active == _job:
		_job.cancelled.post()
	_active = null
	_pending = null
	if current_score:
		_fade = 0.012
	current_score = null

func get_playback_position() -> float:
	return _output.get_playback_position() if current_score else 0.0

func _process(delta: float) -> void:
	if _fade > 0:
		_fade = maxf(0, _fade-delta)
		_output.volume_linear = db_to_linear(volume_db)*_fade/0.012
		if _fade > 0:
			return
		_output.stop()
	if _task == -1 or not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if _job != _active:
		_job = null
		_launch()
		return
	current_score = _job.score
	_output.stream = MumblishRenderer.wav(_job.bytes)
	_job = null
	_active = null
	_output.volume_db = volume_db
	_output.play()
	started.emit()

func _completed() -> void:
	if current_score:
		current_score = null
		finished.emit()

func _exit_tree() -> void:
	stop()
	_output.stop()
	_fade = 0
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_job = null
