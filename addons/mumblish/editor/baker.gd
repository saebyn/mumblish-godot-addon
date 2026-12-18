@tool
class_name MumblishBaker
extends RefCounted

signal progress(fraction: float, detail: String)

const SETTINGS := {
	"compress/mode":0, "force/8_bit":false, "force/mono":false,
	"force/max_rate":false, "edit/trim":false, "edit/normalize":false, "edit/loop_mode":1
}
var message := ""
var cancelled := false
var _staged := {}
var _backup := {}
var _task := -1
var _bytes: PackedByteArray

func cancel() -> void:
	cancelled = true

func _generate(slot: Dictionary, key: String) -> void:
	var parts := key.split("-")
	_bytes = MumblishSynth.bake(slot.voice,parts[1],slot.bases[parts[0]],slot.seeds[key])

static func sample_path(path: String, id: String, key: String) -> String:
	return path.get_basename()+"-samples/"+id+"-"+key+".wav"

func bake(recipe: MumblishBankRecipe, path: String) -> Error:
	var tree := Engine.get_main_loop() as SceneTree
	var fs := EditorInterface.get_resource_filesystem()
	path = path.simplify_path()
	if not path.begins_with("res://") or path.begins_with("res://addons/") or not path.ends_with(".tres"):
		return _fail("Choose a .tres under res:// outside addons/.")
	var old: MumblishVoiceBank
	if FileAccess.file_exists(path):
		old = ResourceLoader.load(path,"",ResourceLoader.CACHE_MODE_IGNORE) as MumblishVoiceBank
		if not old or old.bank_id != recipe.bank_id:
			return _fail("Destination belongs to a different resource. Choose a new bank path.")
	var bank := MumblishVoiceBank.new()
	bank.bank_id = recipe.bank_id
	bank.reactions = recipe.reactions
	var count := 0
	for slot in recipe.slots:
		var id: String = slot.id
		if not id.is_valid_filename() or id in bank.slots:
			return _fail("Invalid or duplicate slot ID: "+id)
		var prev: Dictionary = old.slots.get(id,{}) if old else {}
		var old_synth := int(prev.get("synth_version",1)) != MumblishSynth.VERSION
		bank.slots[id] = {"voice":slot.voice,"defaults":slot.defaults,"id":id,"label":slot.label,
			"bases":slot.bases,"seeds":slot.seeds,"seed":slot.seed,"samples":{},"synth_version":MumblishSynth.VERSION}
		for key: String in slot.seeds:
			var file := sample_path(path,id,key)
			var existing := FileAccess.file_exists(file)
			var prior := prev.get("samples",{}).get(key) as AudioStreamWAV
			if existing and (not prior or prior.resource_path != file):
				return _fail("Refusing to overwrite unowned sample: "+file)
			if not existing or old_synth or prev.seeds[key] != slot.seeds[key] or not MumblishVoiceBank.valid_sample(prior):
				progress.emit(0.8*count/(recipe.slots.size()*16), "Rendering %s / %s" % [id,key])
				_task = WorkerThreadPool.add_task(_generate.bind(slot,key))
				while not WorkerThreadPool.is_task_completed(_task):
					await tree.process_frame
				WorkerThreadPool.wait_for_task_completion(_task)
				_task = -1
				if cancelled:
					return _fail("Cancelled before import.")
				if _bytes.size()!=57600:
					return _fail("Wrong PCM length: "+file)
				_staged[file] = _bytes
			count += 1
	while fs.is_scanning():
		await tree.process_frame
	if cancelled:
		return _fail("Cancelled.")
	if not _staged.is_empty():
		progress.emit(0.82,"Importing %d samples" % _staged.size())
		if DirAccess.make_dir_recursive_absolute(path.get_basename()+"-samples") != OK:
			return _fail("Cannot create sample folder.")
		for file: String in _staged:
			if not _write_source(file,_staged[file]):
				return _fail("Cannot write "+file)
		var added := PackedStringArray()
		var modified := PackedStringArray()
		for file: String in _staged:
			if _backup[file] == null:
				added.append(file)
			else:
				modified.append(file)
		if not added.is_empty():
			fs.scan()
			# Incremental scans may report is_scanning() == false before the
			# editor has registered the new directory and imported its WAVs.
			var deadline := Time.get_ticks_msec()+60000
			for file in added:
				while fs.is_scanning() or not _import_ready(file):
					if Time.get_ticks_msec()>deadline:
						return _fail("Import timed out: "+file)
					await tree.process_frame
			await tree.process_frame
		if not modified.is_empty():
			fs.reimport_files(modified)
	progress.emit(0.94,"Checking imported PCM")
	for slot in recipe.slots:
		for key: String in slot.seeds:
			var file := sample_path(path,slot.id,key)
			var sample := ResourceLoader.load(file,"",ResourceLoader.CACHE_MODE_REPLACE) as AudioStreamWAV
			if not MumblishVoiceBank.valid_sample(sample) or sample.data != FileAccess.get_file_as_bytes(file).slice(44) \
					or (_staged.has(file) and sample.data != _staged[file]):
				return _fail("Import did not preserve PCM16: "+file)
			bank.slots[slot.id].samples[key] = sample
	if cancelled:
		return _fail("Cancelled during import.")
	var unchanged := old and _staged.is_empty() and _same(old,bank)
	if not unchanged:
		var temp := path.get_base_dir().path_join(".mumblish-"+bank.bank_id+".tres")
		if ResourceSaver.save(bank,temp) != OK:
			return _fail("Cannot stage bank at "+temp)
		if old:
			ResourceSaver.set_uid(temp,ResourceLoader.get_resource_uid(path))
		if DirAccess.rename_absolute(temp,path) != OK:
			DirAccess.remove_absolute(temp)
			return _fail("Cannot publish bank at "+path)
		fs.update_file(path)
		ResourceLoader.load(path,"",ResourceLoader.CACHE_MODE_REPLACE)
	recipe.destination = path
	recipe.baked = {}
	for slot in recipe.slots:
		recipe.baked[slot.id] = fingerprint(slot)
	message = "%d WAVs written · %s" % [_staged.size(),path]
	_backup.clear()
	_staged.clear()
	progress.emit(1.0,message)
	return OK

static func fingerprint(slot: Dictionary) -> String:
	return JSON.stringify([MumblishSynth.VERSION,slot.seed,slot.voice,slot.defaults,slot.seeds])

static func _import_ready(file: String) -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(file+".import")==OK and cfg.has_section_key("remap","path") \
		and FileAccess.file_exists(cfg.get_value("remap","path"))

static func _same(a: MumblishVoiceBank, b: MumblishVoiceBank) -> bool:
	if a.slots.size()!=b.slots.size() or a.reactions.size()!=b.reactions.size():
		return false
	for id in a.slots:
		if not b.slots.has(id) or a.slots[id].label!=b.slots[id].label or fingerprint(a.slots[id])!=fingerprint(b.slots[id]):
			return false
	for key in a.reactions:
		if not b.reactions.has(key) or a.reactions[key].beats!=b.reactions[key].beats:
			return false
	return true

func _write_source(file: String, pcm: PackedByteArray) -> bool:
	for target: String in [file,file+".import"]:
		_backup[target] = FileAccess.get_file_as_bytes(target) if FileAccess.file_exists(target) else null
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(file+".import"):
		if cfg.load(file+".import") != OK:
			return false
	else:
		cfg.set_value("remap","importer","wav")
		cfg.set_value("remap","type","AudioStreamWAV")
	for param in SETTINGS:
		cfg.set_value("params",param,SETTINGS[param])
	return cfg.save(file+".import")==OK and MumblishRenderer.wav(pcm).save_to_wav(file)==OK

func _fail(reason: String) -> Error:
	message = reason
	var restore := PackedStringArray()
	for file: String in _backup:
		if _backup[file] == null:
			DirAccess.remove_absolute(file)
		else:
			var handle := FileAccess.open(file,FileAccess.WRITE)
			if handle:
				handle.store_buffer(_backup[file])
				handle.close()
			if file.ends_with(".wav"):
				restore.append(file)
	if not restore.is_empty():
		EditorInterface.get_resource_filesystem().reimport_files(restore)
	if not _backup.is_empty():
		EditorInterface.get_resource_filesystem().scan()
	_backup.clear()
	_staged.clear()
	return FAILED
