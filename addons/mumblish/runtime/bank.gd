@tool
class_name MumblishVoiceBank
extends Resource

const VOWELS := ["ah","eh","ee","oh","ooh","uh","ih","mm"]
@export var version := 1
@export var bank_id: String
@export var slots: Dictionary:
	set(value):
		slots = value
		_cache.clear()
		for slot: Dictionary in slots.values():
			slot.bases = frequencies(slot.voice.pitch)
@export var reactions := MumblishReaction.presets()
var _cache := {}
var last_error := ""

## Derive again on load: text resource parsing can move the high base by one ULP.
static func frequencies(pitch: float) -> Dictionary:
	return {"normal":pitch, "high":pitch*pow(2,7.0/12.0)}

func create_profile(id: StringName, delivery_seed: Variant = null) -> MumblishVoiceProfile:
	last_error = ""
	if not slots.has(id):
		last_error = "Unknown slot '%s' in bank %s." % [id,bank_id]
		return null
	var profile := MumblishVoiceProfile.from_dict({"slot_id":id, "bank_id":bank_id, "delivery":slots[id].defaults})
	if delivery_seed != null:
		MumblishVoiceProfile.personalize(profile.delivery, delivery_seed)
	return profile

func validate(profile: MumblishVoiceProfile) -> String:
	if not profile:
		return last_error if last_error else "Create a profile before speaking."
	if version != 1 or not bank_id or profile.bank_id != bank_id:
		return "Use a version 1 profile from bank '%s'." % bank_id
	if not slots.has(profile.slot_id):
		return "Unknown voice slot '%s'." % profile.slot_id
	var slot: Dictionary = slots[profile.slot_id]
	for field in slot.defaults:
		if not profile.delivery.has(field):
			return "Missing delivery control '%s'." % field
	if profile.delivery.rate <= 0:
		return "Rate must be positive."
	for register in ["normal","high"]:
		for v in VOWELS:
			var key: String = register+"-"+v
			var sample := slot.samples.get(key) as AudioStreamWAV
			if not valid_sample(sample):
				return "Missing or invalid sample %s/%s. Rebake the slot." % [profile.slot_id,key]
	return ""

static func valid_sample(sample: AudioStreamWAV) -> bool:
	return sample and sample.format == AudioStreamWAV.FORMAT_16_BITS and sample.mix_rate == 24000 \
		and not sample.stereo and sample.loop_mode == AudioStreamWAV.LOOP_DISABLED and sample.data.size() == 57600

## Called on the main thread. The returned buffers are immutable by convention.
func samples_for(id: StringName) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var slot: Dictionary = slots[id]
	var data := {"bases":slot.bases.duplicate(), "samples":{}}
	for key: String in slot.samples:
		var wav: AudioStreamWAV = slot.samples[key]
		data.samples[key] = wav.data
	_cache[id] = data
	return data
