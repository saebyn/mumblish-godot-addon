@tool
class_name MumblishReaction
extends Resource

@export var name: StringName
@export var beats: Array[Dictionary]

static func beat(v: String, ms: float, start: float, end: float, bend: float, gain: float,
		gap: float = 0, join: String = "soft", shake: float = 0) -> Dictionary:
	return {"v":v, "ms":ms, "start":start, "end":end, "bend":bend, "gain":gain, "gap":gap, "join":join, "shake":shake}

static func presets() -> Dictionary:
	var gestures := {
		"Startled":[beat("uh",225,-2,9,3,98,0,"catch")],
		"Confused":[beat("mm",245,-2,-4,-1,55),beat("eh",320,-3,6,-2,78,-55,"glide")],
		"Alarmed":[beat("ah",115,3,6,1,64,0,"catch"),beat("ah",145,5,8,2,76,32,"catch"),beat("ah",352,7,5,4,99,38,"catch",22)],
		"Pleading":[beat("ih",159,2,6,1,70),beat("eh",451,6,0,2,92,-53,"glide",37),beat("ooh",265,0,3,-2,56,-46,"glide")],
		"Frustrated":[beat("mm",168,-2,1,-2,60),beat("uh",385,5,-6,1,99,-18,"catch",30)],
		"Complaining":[beat("oh",342,3,-2,3,91),beat("ih",135,-1,2,0,60,25),beat("ah",392,3,-3,-1,81,-16,"glide")],
		"Panicking":[beat("uh",110,1,5,2,69,0,"catch"),beat("eh",142,5,2,2,82,14,"catch"),beat("ih",142,4,8,1,72,13,"catch"),beat("ah",375,8,3,3,100,28,"catch",65)],
		"Terrified":[beat("ih",126,0,8,1,63,0,"catch"),beat("ah",1050,8,4,3,97,-56,"glide",94),beat("uh",260,5,-1,0,48,-68,"air",63)],
		"Hurt":[beat("ah",117,6,1,0,98,0,"catch"),beat("mm",258,1,-6,-2,54,-23,"glide",35)],
		"Relieved":[beat("ah",270,3,1,1,79,0,"air"),beat("oh",309,1,-3,0,55,-68,"glide"),beat("uh",382,-3,-6,0,33,-62,"air")],
		"Celebrating":[beat("ooh",192,1,5,-1,71),beat("ee",227,4,9,2,87,-45,"glide"),beat("ooh",448,8,3,3,93,58,"catch",12)]
	}
	var results := {}
	for key: String in gestures:
		var r := MumblishReaction.new()
		r.name = key
		r.beats.assign(gestures[key])
		results[key] = r
	return results
