@tool
class_name MumblishPreview
extends RefCounted

static func render(plan: Array[Dictionary], cache: Dictionary) -> PackedFloat32Array:
	for item in plan:
		var slot: Dictionary = item.slot
		var samples := {}
		for e: Dictionary in item.score.events:
			var register := MumblishRenderer.register_for(e)
			var key: String = register+"-"+e.v
			var tag := "%d:%s:%d" % [MumblishSynth.VERSION,key,slot.seeds[key]]
			if not cache.has(tag):
				if cache.size() >= 256:
					cache.erase(cache.keys()[0])
				cache[tag] = MumblishSynth.bake(slot.voice,e.v,slot.bases[register],slot.seeds[key])
			samples[key] = cache[tag]
		item.data = {"samples":samples, "bases":slot.bases}
	return MumblishAudition.mix(plan)
