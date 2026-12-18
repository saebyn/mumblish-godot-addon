extends Node3D

@onready var speaker: MumblishPlayer3D = $Speaker
@onready var crowd: AudioStreamPlayer = $Crowd
var voice := OptionButton.new()
var reaction := OptionButton.new()
var line := LineEdit.new()
var reveal := Label.new()
var position_slider := HSlider.new()

func _ready() -> void:
	var ui := VBoxContainer.new()
	add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_MINSIZE,44)
	ui.add_theme_constant_override("separation",14)
	var title := Label.new()
	title.text = "Mumblish   /   Voice studio"
	title.add_theme_font_size_override("font_size",28)
	ui.add_child(title)
	line.text = "The moon is bright, are you awake?"
	line.text_submitted.connect(func(_message: String) -> void: speak())
	ui.add_child(line)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation",12)
	ui.add_child(actions)
	for id: String in speaker.bank.slots:
		voice.add_item(speaker.bank.slots[id].label)
		voice.set_item_metadata(voice.item_count-1,id)
	actions.add_child(voice)
	_button(actions,"Speak",speak)
	for name_key: String in speaker.bank.reactions:
		reaction.add_item(name_key)
	actions.add_child(reaction)
	_button(actions,"React",react)
	_button(actions,"Panic × 6",panic)
	_button(actions,"Interrupt",interrupt)
	reveal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reveal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reveal.add_theme_font_size_override("font_size",22)
	reveal.modulate = Color("80ecdc")
	ui.add_child(reveal)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ui.add_child(spacer)
	var caption := Label.new()
	caption.text = "Drag to move the 3D speaker"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui.add_child(caption)
	position_slider.min_value = -4.5
	position_slider.max_value = 4.5
	position_slider.step = 0.01
	position_slider.value_changed.connect(func(x: float) -> void: speaker.position.x = x)
	ui.add_child(position_slider)

func _button(parent: Control, text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	parent.add_child(b)

func profile() -> MumblishVoiceProfile:
	return speaker.bank.create_profile(voice.get_selected_metadata())

func speak() -> void:
	interrupt()
	if speaker.speak(line.text,profile(),4217)!=OK:
		reveal.text = speaker.last_error

func react() -> void:
	interrupt()
	speaker.react(reaction.text,profile(),4218)
	reveal.text = reaction.text

func interrupt() -> void:
	speaker.stop()
	crowd.stop()
	reveal.text = ""

func panic() -> void:
	interrupt()
	if not crowd.stream:
		var plan := MumblishAudition.panic(speaker.bank.slots.values(),speaker.bank.reactions,4217)
		for item in plan:
			item.data = speaker.bank.samples_for(item.slot.id)
		crowd.stream = MumblishRenderer.wav(MumblishRenderer.quantize(MumblishAudition.mix(plan)))
	reveal.text = "Six voices   /   Take 4217"
	crowd.play()

func _process(_delta: float) -> void:
	var score := speaker.current_score
	if not score:
		$Speaker/Ball.scale = Vector3.ONE
		return
	var t := speaker.get_playback_position()
	if score.chars:
		reveal.text = "".join(score.chars.slice(0,score.times.bsearch(t,false)))
	var pulse := 0.0
	for event in score.events:
		if t>=event.t and t<=event.t+event.d:
			pulse = sin(PI*(t-event.t)/event.d)*0.28
	$Speaker/Ball.scale = Vector3.ONE*(1+pulse)
