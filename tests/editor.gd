@tool
extends EditorPlugin

var failed := false

func _enter_tree() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> void:
	if not value:
		push_error(label)
		failed = true

func _run() -> void:
	await get_tree().create_timer(1).timeout
	var main := EditorInterface.get_editor_main_screen()
	EditorInterface.set_plugin_enabled("mumblish",true)
	await get_tree().process_frame
	var panel := main.get_node_or_null("Mumblish")
	check(panel != null, "main screen missing")
	if not panel:
		get_tree().quit(1)
		return
	EditorInterface.set_main_screen_editor("Mumblish")
	await get_tree().process_frame
	await _bake_controls(panel)
	var recipe := MumblishBankRecipe.create(1,2)
	recipe.generate(0,7910)
	panel.set_recipe(recipe)
	panel.edit("air",21)
	panel.undo()
	check(panel.recipe.slots[0].voice.air==8,"undo")
	panel.redo()
	check(panel.recipe.slots[0].voice.air==21,"redo")
	panel.undo()
	panel.play()
	await get_tree().create_timer(2).timeout
	check(panel.audio.playing,"preview became audible")
	panel.play()
	EditorInterface.set_plugin_enabled("mumblish",false)
	await get_tree().process_frame
	check(not main.has_node("Mumblish"),"tab removed")
	EditorInterface.set_plugin_enabled("mumblish",true)
	await get_tree().process_frame
	check(main.has_node("Mumblish"),"tab restored")
	EditorInterface.set_plugin_enabled("mumblish",false)
	await _bakes(recipe)
	print("EDITOR ", "FAILED" if failed else "PASSED")
	get_tree().quit(int(failed))

func _bake_controls(panel: Control) -> void:
	var bake: Button
	var cancel: Button
	for button: Button in panel.find_children("*","Button",true,false):
		if button.text == "Bake": bake = button
		if button.text == "Cancel bake": cancel = button
	var bar := panel.find_children("*","ProgressBar",true,false).front() as ProgressBar
	check(bake.is_visible_in_tree() and not cancel.is_visible_in_tree() and not bar.is_visible_in_tree(),
		"opening the tab should show only the idle bake action")
	var recipe := MumblishBankRecipe.create(1,1)
	recipe.destination = "res://preview.tres"
	panel.set_recipe(recipe)
	bake.pressed.emit()
	check(cancel.is_visible_in_tree() and bar.is_visible_in_tree(),"show progress and cancel while baking")
	cancel.pressed.emit()
	var deadline := Time.get_ticks_msec()+2000
	while cancel.is_visible_in_tree() and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	check(not cancel.is_visible_in_tree() and not bar.is_visible_in_tree(),"hide bake controls after cancellation")

func _bakes(recipe: MumblishBankRecipe) -> void:
	var path := "res://bank.tres"
	var baker := MumblishBaker.new()
	var start := Time.get_ticks_msec()
	check(await baker.bake(recipe,path)==OK,baker.message)
	print("Two-voice bake ms: ", Time.get_ticks_msec()-start)
	var bank := load(path) as MumblishVoiceBank
	var score := MumblishScore.dialogue("A little comedy!", recipe.slots[0].defaults, 42)
	var plan: Array[Dictionary] = [{"slot":recipe.slots[0], "score":score, "delay":0.0}]
	check(MumblishPreview.render(plan,{})==MumblishRenderer.render(score,recipe.slots[0].defaults,
		bank.samples_for("slot-01")),"draft differs from imported playback")
	var original := FileAccess.get_sha256(path)
	var wav := "res://bank-samples/slot-01-high-ah.wav"
	var uid := ResourceLoader.get_resource_uid(wav)
	var bank_uid := ResourceLoader.get_resource_uid(path)
	var first := FileAccess.get_sha256(wav)
	var second := FileAccess.get_sha256(wav.replace("01","02"))
	check(await baker.bake(recipe,path)==OK and FileAccess.get_sha256(path)==original and
		baker.message.begins_with("0 WAVs"),"unchanged bake")
	# Original banks stored the seeds but did not identify the vowel synth.
	for slot: Dictionary in bank.slots.values():
		slot.erase("synth_version")
	check(ResourceSaver.save(bank,path)==OK,"save unversioned bank fixture")
	check(await baker.bake(recipe,path)==OK and baker.message.begins_with("32 WAVs"),
		"rebake old vowel sources even when voice seeds match")
	recipe.edit(0,"pitch",145)
	check(await baker.bake(recipe,path)==OK and baker.message.begins_with("16 WAVs"),"one timbre")
	check(FileAccess.get_sha256(wav)!=first and second==FileAccess.get_sha256(wav.replace("01","02")),"only slot 1 changed")
	check(ResourceLoader.get_resource_uid(wav)==uid and ResourceLoader.get_resource_uid(path)==bank_uid,"UIDs preserved")
	recipe.edit(1,"blend",5)
	check(await baker.bake(recipe,path)==OK and baker.message.begins_with("0 WAVs"),"delivery-only change")
	original = FileAccess.get_sha256(path)
	first = FileAccess.get_sha256(wav)
	recipe.edit(0,"pitch",170)
	var cancel := func(amount: float,_message: String) -> void:
		if amount>=0.94: baker.cancel()
	baker.progress.connect(cancel)
	check(await baker.bake(recipe,path)!=OK and FileAccess.get_sha256(path)==original
		and FileAccess.get_sha256(wav)==first, "rollback after import")
	baker.progress.disconnect(cancel)
