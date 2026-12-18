@tool
class_name MumblishAudition
extends RefCounted

const ORDER := ["Panicking","Alarmed","Terrified","Startled","Pleading","Confused"]

static func panic(slots: Array, reactions: Dictionary, take: int, intensity: float = 80) -> Array[Dictionary]:
	var plan: Array[Dictionary]
	var rnd := MumblishRandom.new(take)
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var score := MumblishScore.reaction(reactions[ORDER[i]],slot.defaults,take+i,intensity)
		plan.append({"slot":slot, "score":score, "delay":i*(0.093+0.08*rnd.unit()), "seed":take+i, "reaction":ORDER[i]})
	return plan

## Each take is rendered independently. Only a group gets the extra mix pass.
static func mix(plan: Array[Dictionary]) -> PackedFloat32Array:
	var duration := 0.0
	for item in plan:
		duration = maxf(duration,item.delay+item.score.duration)
	var pcm := PackedFloat32Array()
	pcm.resize(ceili(duration*MumblishRenderer.SR))
	for item in plan:
		var audio := MumblishRenderer.render(item.score,item.slot.defaults,item.data)
		if plan.size() == 1:
			return audio
		var offset := floori(item.delay*MumblishRenderer.SR)
		for i in mini(pcm.size()-offset,audio.size()):
			pcm[offset+i] += audio[i]
	MumblishRenderer.level(pcm,0.135)
	return pcm
