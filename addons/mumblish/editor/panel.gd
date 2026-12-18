@tool
extends VBoxContainer

const CONTROLS := {
	"pitch":["Resting pitch",75,320,"Hz"], "tract":["Tract",72,140,"%"],
	"clarity":["Clarity",0,120,"%"], "air":["Breathiness",0,100,"%"], "rasp":["Roughness",0,100,"%"],
	"pitchCents":["Pitch offset",-30,30,"ct"], "rate":["Rate",60,160,"%"],
	"length":["Vowel length",65,320,"ms"], "variation":["Variation",0,100,"%"],
	"vibRate":["Vibrato rate",0.5,9,"Hz"], "vibDepth":["Vibrato depth",0,120,"ct"],
	"attack":["Attack",4,85,"ms"], "release":["Release",8,160,"ms"], "blend":["Overlap",0,85,"ms"]
}

var recipe: MumblishBankRecipe
var recipe_path := ""
var selected := 0
var audio := AudioStreamPlayer.new()
var _rows := VBoxContainer.new()
var _bank_seed: SpinBox
var _count: SpinBox
var _controls := {}
var _title: Label
var _status: Label
var _details: Label
var _path := LineEdit.new()
var _progress_row: HBoxContainer
var _bar := ProgressBar.new()
var _dialog := EditorFileDialog.new()
var _confirm := ConfirmationDialog.new()
var _action: Callable
var _history: Array[Dictionary]
var _future: Array[Dictionary]
var _text := LineEdit.new()
var _mood: OptionButton
var _intensity: SpinBox
var _pace: SpinBox
var _seed: SpinBox
var _vowel: OptionButton
var _reaction: OptionButton
var _groups: Array[Button]
var _meter: Label
var _debounce := Timer.new()
var _last: Array[Dictionary]
var _pending: Array[Dictionary]
var _cache := {}
var _job := -1
var _result: PackedByteArray
var _discard := false
var _baker: MumblishBaker
var _body := VBoxContainer.new()

func _label(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	return row

func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _number(parent: Control, title: String, minimum: float, maximum: float, value: float, unit := "") -> SpinBox:
	if title: _label(parent,title)
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.value = value
	spin.suffix = unit
	parent.add_child(spin)
	return spin

func _options(parent: Control, items: Array) -> OptionButton:
	var menu := OptionButton.new()
	for item: String in items: menu.add_item(item)
	parent.add_child(menu)
	return menu

func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(audio)
	add_child(_dialog)
	add_child(_confirm)
	add_child(_debounce)
	_debounce.one_shot = true
	_debounce.timeout.connect(play)
	_confirm.confirmed.connect(func() -> void: _action.call())
	_dialog.add_filter("*.tres","Godot resource")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(scroll)
	scroll.add_child(_body)
	_body.size_flags_horizontal = SIZE_EXPAND_FILL
	var head := _row(_body)
	_button(head,"New",func() -> void: set_recipe(MumblishBankRecipe.create()))
	_button(head,"Open…",func() -> void: _choose(_open,true))
	_button(head,"Save",_save)
	_button(head,"Save As…",func() -> void: _choose(_save_as))
	_title = _label(head,"")
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var tools := _row(_body)
	_bank_seed = _number(tools,"Bank seed",0,4294967295,1)
	_bank_seed.custom_minimum_size.x = 144
	_bank_seed.value_changed.connect(func(n: float) -> void: recipe.bank_seed = int(n))
	_count = _number(tools,"Voices",1,9999,16)
	_count.allow_greater = true
	_button(tools,"Resize",_resize)
	_button(tools,"Regenerate unlocked",func() -> void: _warn(_regenerate))
	var columns := _row(_body)
	var list := ScrollContainer.new()
	columns.add_child(list)
	list.custom_minimum_size = Vector2(350,400)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_child(_rows)
	var design := VBoxContainer.new()
	columns.add_child(design)
	design.size_flags_horizontal = SIZE_EXPAND_FILL
	var buttons := _row(design)
	_button(buttons,"Reset",_reset)
	_button(buttons,"Undo",undo)
	_button(buttons,"Redo",redo)
	_button(buttons,"↑",_move.bind(-1))
	_button(buttons,"↓",_move.bind(1))
	for key: String in CONTROLS:
		if key == "pitchCents": design.add_child(HSeparator.new())
		var spec: Array = CONTROLS[key]
		var line := _row(design)
		_label(line,spec[0]).custom_minimum_size.x = 115
		var slider := HSlider.new()
		slider.size_flags_horizontal = SIZE_EXPAND_FILL
		slider.custom_minimum_size.x = 75
		line.add_child(slider)
		var value := _number(line,"",spec[1],spec[2],spec[1],spec[3])
		value.step = 0.1 if key=="vibRate" else 1.0
		value.share(slider)
		_controls[key] = value
		value.value_changed.connect(func(n: float) -> void: edit(key,n))
	_body.add_child(HSeparator.new())
	_text.text = "The moon is bright, are you awake?"
	_body.add_child(_text)
	var delivery := _row(_body)
	_mood = _options(delivery,MumblishScore.MOODS.keys())
	_intensity = _number(delivery,"Intensity",0,100,80,"%")
	_pace = _number(delivery,"Reveal",1,250,48,"ms")
	_seed = _number(delivery,"Take",0,4294967295,4217)
	_seed.custom_minimum_size.x = 142
	var transport := _row(_body)
	_button(transport,"Play",play)
	_button(transport,"Stop",stop)
	_button(transport,"Replay",_replay)
	_button(transport,"New Take",_new_take)
	_vowel = _options(transport,MumblishVoiceBank.VOWELS)
	_button(transport,"Vowel",play.bind("vowel"))
	_reaction = _options(transport,[])
	_button(transport,"React",play.bind("reaction"))
	var group := _row(_body)
	for n in [4,6]:
		_groups.append(_button(group,"Panic × %d" % n,play.bind(str(n))))
	_meter = _label(group,"")
	_body.add_child(HSeparator.new())
	var destination := _row(_body)
	_path.placeholder_text = "res://voices/cast.tres"
	_path.size_flags_horizontal = SIZE_EXPAND_FILL
	destination.add_child(_path)
	_button(destination,"Browse…",func() -> void: _choose(func(p: String) -> void: _path.text = p))
	_button(destination,"Bake",_bake)
	_details = _label(_body,"")
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_progress_row = _row(self)
	_progress_row.hide()
	_bar.size_flags_horizontal = SIZE_EXPAND_FILL
	_progress_row.add_child(_bar)
	_button(_progress_row,"Cancel bake",func() -> void:
		if _baker: _baker.cancel())
	_status = _label(self,"")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	set_recipe(MumblishBankRecipe.create())

func set_recipe(value: MumblishBankRecipe, path := "") -> void:
	stop()
	_history.clear()
	_future.clear()
	_last.clear()
	recipe = value
	recipe_path = path
	selected = 0
	_title.text = path if path else "Unsaved recipe"
	_path.text = recipe.destination
	_bank_seed.set_value_no_signal(recipe.bank_seed)
	_reaction.clear()
	for key in recipe.reactions: _reaction.add_item(key)
	_refresh()

func _refresh() -> void:
	selected = clampi(selected,0,recipe.slots.size()-1)
	_count.set_value_no_signal(recipe.slots.size())
	for node in _rows.get_children():
		_rows.remove_child(node)
		node.queue_free()
	for i in recipe.slots.size():
		var slot := recipe.slots[i]
		var entry := VBoxContainer.new()
		_rows.add_child(entry)
		var row := _row(entry)
		_button(row,("● " if i==selected else "")+slot.id,_select.bind(i))
		var label := LineEdit.new()
		label.text = slot.label
		label.custom_minimum_size.x = 100
		label.text_changed.connect(func(text: String) -> void: slot.label = text)
		row.add_child(label)
		var lock := CheckBox.new()
		lock.text = "Lock"
		lock.button_pressed = slot.locked
		lock.toggled.connect(func(on: bool) -> void:
			slot.locked = on
			_refresh.call_deferred())
		row.add_child(lock)
		_button(row,"▶",_listen.bind(i))
		_button(row,"↻",_reroll.bind(i)).disabled = slot.locked
		_label(entry,"Seed %d   ·   %d Hz" % [slot.seed,slot.voice.pitch])
	var current := recipe.slots[selected]
	for key in _controls:
		_controls[key].set_value_no_signal(current.voice.get(key,current.defaults.get(key)))
	_groups[0].disabled = recipe.slots.size()<4
	_groups[1].disabled = recipe.slots.size()<6
	_summary()

func _summary() -> void:
	var changes := PackedStringArray()
	for slot in recipe.slots:
		if recipe.baked.get(slot.id,"")!=MumblishBaker.fingerprint(slot):
			changes.append(slot.id)
	_details.text = "%s PCM  ·  Changed: %s" % [String.humanize_size(recipe.slots.size()*921600),
		", ".join(changes) if changes else "none"]

func _select(i: int) -> void:
	selected = i
	_refresh()

func _listen(i: int) -> void:
	_select(i)
	play()

func _snapshot() -> Dictionary:
	return {"slots":recipe.slots.duplicate(true),"selected":selected}

func _record() -> void:
	_history.append(_snapshot())
	if _history.size()>64: _history.pop_front()
	_future.clear()

func _restore(from: Array[Dictionary], to: Array[Dictionary]) -> void:
	if from.is_empty(): return
	to.append(_snapshot())
	var state: Dictionary = from.pop_back()
	recipe.slots = state.slots
	_select(state.selected)

func undo() -> void:
	_restore(_history,_future)

func redo() -> void:
	_restore(_future,_history)

func edit(key: String, value: float) -> void:
	_record()
	recipe.edit(selected,key,value)
	_summary()
	stop()
	_debounce.start(0.22)

func _reset() -> void:
	_record()
	recipe.generate(selected,recipe.slots[selected].seed)
	_refresh()

func _move(delta: int) -> void:
	_record()
	recipe.move(selected,selected+delta)
	_select(selected+delta)

func _warn(action: Callable) -> void:
	if recipe.baked.is_empty():
		action.call()
	else:
		_action = action
		_confirm.dialog_text = "This can replace or remove previously baked voices. Continue?"
		_confirm.popup_centered()

func _resize() -> void:
	var resize := func() -> void:
		_record()
		recipe.resize(int(_count.value))
		_refresh()
	if _count.value < recipe.slots.size(): _warn(resize)
	else: resize.call()

func _reroll(i: int) -> void:
	_warn(func() -> void:
		_record()
		recipe.reroll(i)
		_select(i))

func _regenerate() -> void:
	_record()
	recipe.regenerate()
	_refresh()

func _choose(action: Callable, opening := false) -> void:
	for connection in _dialog.file_selected.get_connections():
		_dialog.file_selected.disconnect(connection.callable)
	_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE if opening else EditorFileDialog.FILE_MODE_SAVE_FILE
	_dialog.file_selected.connect(action,CONNECT_ONE_SHOT)
	_dialog.popup_centered_ratio(0.65)

func _open(path: String) -> void:
	var value := ResourceLoader.load(path,"",ResourceLoader.CACHE_MODE_IGNORE) as MumblishBankRecipe
	if value and value.generation_version == 1 and value.slots.size()>0:
		set_recipe(value,path)
	else:
		_status.text = "Open a version 1 MumblishBankRecipe."

func _save_as(path: String) -> void:
	if path == recipe_path or path == recipe.destination:
		_status.text = "Choose a new recipe path."
		return
	set_recipe(recipe.fork(),path)
	_save()

func _save() -> void:
	if not recipe_path:
		_choose(func(p: String) -> void:
			recipe_path = p
			_save())
		return
	if recipe_path == recipe.destination or ResourceSaver.save(recipe,recipe_path)!=OK:
		_status.text = "Cannot save recipe here."
		return
	_title.text = recipe_path
	_status.text = "Recipe saved."
	EditorInterface.get_resource_filesystem().update_file(recipe_path)

func _bake() -> void:
	if _baker: return
	if not _path.text or _path.text == recipe_path:
		_status.text = "Choose a bank path separate from the recipe."
		return
	_baker = MumblishBaker.new()
	_baker.progress.connect(_progress)
	_bar.value = 0
	_progress_row.show()
	_body.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	var status := await _baker.bake(recipe,_path.text)
	_body.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_progress_row.hide()
	_status.text = _baker.message
	_baker = null
	if status==OK: _summary()

func _progress(fraction: float, message: String) -> void:
	_bar.value = 100*fraction
	_status.text = message

func play(mode := "line") -> void:
	var slot := recipe.slots[selected].duplicate(true)
	var take := int(_seed.value)
	var amount := _intensity.value
	if mode in ["4","6"]:
		_last = MumblishAudition.panic(recipe.slots.slice(0,int(mode),1,true),recipe.reactions,take,amount)
	else:
		var score: MumblishScore
		match mode:
			"vowel":
				var gesture := MumblishReaction.new()
				gesture.beats.append(MumblishReaction.beat(_vowel.text,600,0,0,0,85))
				score = MumblishScore.reaction(gesture,slot.defaults,take,amount)
			"reaction":
				score = MumblishScore.reaction(recipe.reactions[_reaction.text],slot.defaults,take,amount)
			_:
				score = MumblishScore.dialogue(_text.text,slot.defaults,take,_mood.text,amount,_pace.value)
		_last = [{"slot":slot,"score":score,"delay":0.0}]
	_replay()

func _new_take() -> void:
	_seed.value = (int(_seed.value)+1)&0xffffffff
	play()

func _replay() -> void:
	stop()
	_pending = _last.duplicate(true)
	if _pending: _meter.text = "Rendering…"

func stop() -> void:
	_debounce.stop()
	_pending = []
	_discard = true
	audio.stop()
	_meter.text = ""

func _render(plan: Array[Dictionary]) -> void:
	_result = MumblishRenderer.quantize(MumblishPreview.render(plan,_cache))

func _process(_delta: float) -> void:
	if _job>=0 and WorkerThreadPool.is_task_completed(_job):
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		if not _discard:
			audio.stream = MumblishRenderer.wav(_result)
			audio.play()
	if _job<0 and _pending:
		_discard = false
		_job = WorkerThreadPool.add_task(_render.bind(_pending))
		_pending = []
	if audio.playing:
		var active := PackedStringArray()
		for item in _last:
			var t: float = audio.get_playback_position()-item.delay
			for e: Dictionary in item.score.events:
				if t>=e.t and t<e.t+e.d:
					active.append(e.v+" / "+MumblishRenderer.register_for(e))
		_meter.text = "   ".join(active)
	elif _job<0 and not _pending:
		_meter.text = ""

func _exit_tree() -> void:
	stop()
	if _job>=0: WorkerThreadPool.wait_for_task_completion(_job)
	if _baker:
		_baker.cancel()
		_baker.progress.disconnect(_progress)
