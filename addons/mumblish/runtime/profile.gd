@tool
class_name MumblishVoiceProfile
extends RefCounted

var bank_id: String
var slot_id: StringName
var delivery: Dictionary

func to_dict() -> Dictionary:
	return {"bank_id":bank_id, "slot_id":String(slot_id), "delivery":delivery.duplicate()}

static func from_dict(data: Dictionary) -> MumblishVoiceProfile:
	var profile := MumblishVoiceProfile.new()
	profile.bank_id = data.bank_id
	profile.slot_id = data.slot_id
	profile.delivery = data.delivery.duplicate()
	return profile

static func personalize(x: Dictionary, delivery_seed: int) -> void:
	var rnd := MumblishRandom.new(delivery_seed)
	var pace := floori(6*rnd.signed()+0.5)
	x.pitchCents += floori(30*rnd.signed()+0.5)
	x.rate += pace
	x.length += floori(8*rnd.signed()+0.5)-pace
	x.variation += floori(6*rnd.signed()+0.5)
	x.vibRate = floori(x.vibRate*10+floori(5*rnd.signed()+0.5)+0.5)/10.0
	x.vibDepth += floori(4*rnd.signed()+0.5)
	x.attack += floori(3*rnd.signed()+0.5)
	x.release += floori(6*rnd.signed()+0.5)
	x.blend += floori(4*rnd.signed()+0.5)
