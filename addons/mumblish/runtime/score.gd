@tool
class_name MumblishScore
extends RefCounted

const MOODS := {
	"Calm":[0,1,1,0], "Curious":[1.3,1.18,1,0], "Excited":[3.4,1.55,1.16,0.07],
	"Frustrated":[1.2,1.42,1.04,0.25], "Sleepy":[-1.9,0.63,0.8,0], "Terrified":[5.8,1.6,1.21,0.24]
}
const PUNCT := ",;:!?….\n—–"
const VOWELS := {"a":"ah","e":"eh","i":"ih","o":"oh","u":"uh","y":"ee"}
const ACCENTS := {
	"a":"àáâãäåāăąǎǟǡǻȁȃȧḁạảấầẩẫậắằẳẵặ", "c":"çćĉċčḉ", "d":"ďḋḍḏḑḓ",
	"e":"èéêëēĕėęěȅȇȩḕḗḙḛḝẹẻẽếềểễệ", "g":"ĝğġģǧǵḡ", "h":"ĥȟḣḥḧḩḫẖ",
	"i":"ìíîïĩīĭįǐȉȋḭḯỉị", "j":"ĵǰ", "k":"ķǩḱḳḵ", "l":"ĺļľḷḹḻḽ",
	"m":"ḿṁṃ", "n":"ñńņňǹṅṇṉṋ", "o":"òóôõöōŏőơǒǫǭȍȏȫȭȯȱṍṏṑṓọỏốồổỗộớờởỡợ",
	"p":"ṕṗ", "r":"ŕŗřȑȓṙṛṝṟ", "s":"śŝşšșṡṣṥṧṩ", "t":"ţťțṫṭṯṱẗ",
	"u":"ùúûüũūŭůűųưǔǖǘǚǜȕȗṳṵṷṹṻụủứừửữự", "v":"ṽṿ", "w":"ŵẁẃẅẇẉẘ",
	"x":"ẋẍ", "y":"ýÿŷȳẏỳỵỷỹẙ", "z":"źżžẑẓẕ", "b":"ḃḅḇ", "f":"ḟ"
}

static func _base(ch: String) -> String:
	if ch.unicode_at(0) > 127:
		for base: String in ACCENTS:
			if ch in ACCENTS[base]:
				return base
	return ch

var chars: PackedStringArray
var times: PackedFloat64Array
var events: Array[Dictionary]
var duration := 0.026

static func reaction(gesture: MumblishReaction, x: Dictionary, take: int, intensity: float = 80) -> MumblishScore:
	var result := MumblishScore.new()
	var rnd := MumblishRandom.new(take)
	var amount := intensity/100.0
	var rate: float = x.rate*0.01
	var last := -0.02
	var end := 0.0
	for b in gesture.beats:
		last = maxf(maxf(last+0.02, end+b.gap/(rate*1000)), 0.015)
		var d: float = b.ms*0.001/rate*(1+0.053*rnd.signed())
		var drift: float = rnd.signed()*(x.variation/100.0)
		result.events.append({"v":b.v, "t":last, "d":d, "start":b.start*amount+drift,
			"end":b.end*amount+drift, "bend":b.bend*amount, "shake":b.shake*amount/100,
			"gain":b.gain/100.0*(0.78+0.22*amount), "join":b.join,
			"grit":(0.15 if b.join=="catch" else 0.03)*amount})
		end = last+d
	result._finish(rnd)
	return result

static func dialogue(text: String, delivery: Dictionary, take: int, mood: String = "Calm",
		intensity: float = 80, ms: float = 48, pause_ms: float = 135) -> MumblishScore:
	var result := MumblishScore.new()
	var rnd := MumblishRandom.new(take)
	var amount := intensity / 100.0
	var rate: float = delivery.rate * 0.01 * (1 + (MOODS[mood][2]-1)*amount)
	result._reveal(text, rate, ms, pause_ms)
	var groups := result._nuclei()
	var ci := 0
	var gi := 0
	while ci < result.chars.size():
		var first := gi
		while ci < result.chars.size() and not result.chars[ci] in PUNCT:
			ci += 1
		while gi < groups.size() and groups[gi].index < ci:
			gi += 1
		var split := ci
		while ci < result.chars.size() and result.chars[ci] in PUNCT:
			ci += 1
		result._phrase(groups.slice(first,gi), "".join(result.chars.slice(split,ci)),
			delivery, rate, mood, amount, rnd)
	result._finish(rnd)
	return result

func _reveal(text: String, rate: float, ms: float, pause_ms: float) -> void:
	for part in RegEx.create_from_string("\\X").search_all(text):
		chars.append(part.get_string())
	for i in chars.size():
		times.append(duration)
		var wait := 0.0
		if chars[i] in PUNCT and i+1 < chars.size() and not chars[i+1] in PUNCT:
			if chars[i] in ",;:—–":
				wait = 1.0
			elif chars[i] == "…" or (i >= 2 and "".join(chars.slice(i-2,i+1)) == "..."):
				wait = 2.9
			else:
				wait = 1.85
		duration += (ms + pause_ms * wait) / (rate * 1000)

func _nuclei() -> Array[Dictionary]:
	var groups: Array[Dictionary]
	var letter := RegEx.create_from_string("[\\p{L}\\p{N}]")
	var upper := RegEx.create_from_string("\\p{Lu}.*\\p{Lu}")
	var lower := RegEx.create_from_string("\\p{Ll}")
	var vowels := RegEx.create_from_string("[aeiouy]+")
	var i := 0
	while i < chars.size():
		if not letter.search(chars[i]):
			i += 1
			continue
		var a := i
		var plain := ""
		while i < chars.size() and (letter.search(chars[i]) or chars[i] in "'’"):
			plain += _base(chars[i][0].to_lower())
			i += 1
		var word := "".join(chars.slice(a,i))
		var caps := upper.search(word) != null and not lower.search(word)
		var j := 0
		for m in vowels.search_all(plain):
			var group := m.get_string()
			var v: String = VOWELS[group[0]]
			if group.begins_with("oo"):
				v = "ooh"
			elif group.left(2) in ["ee","ea"]:
				v = "ee"
			var kind := MumblishRandom.fnv("%d_%s~" % [j, plain]) % 9
			groups.append({"index":a+m.get_start(), "v":v, "word":a, "caps":caps, "stress":j==0, "kind":kind})
			j += 1
	return groups

func _phrase(groups: Array[Dictionary], p: String, x: Dictionary, rate: float,
		mood: String, amount: float, rnd: MumblishRandom) -> void:
	var question := "?" in p
	var trail := "..." in p or "…" in p
	var shout := "!" in p
	var scale: float = x.variation / 100.0
	var offset := rnd.signed() * scale * 1.2
	var lively: float = (0.72+0.35*amount) * (1+(MOODS[mood][1]-1)*amount)
	for j in groups.size():
		var g := groups[j]
		var last := j == groups.size()-1
		var pos := float(j) / maxi(1, groups.size()-1)
		var t := times[g.index]
		var cap := int(g.caps)
		var accent := 1.0 if g.stress else -0.62
		var question_word: bool = question and g.word == groups[-1].word
		var tone := offset + (1.45-3.15*pos) + (accent*1.6+rnd.signed()*2.35)*scale
		tone += amount * ((3.1-1.25*pos if shout else 0.0)+cap*3.2
			+(1.7 if question_word else 0.0)-(1.6*pos if trail else 0.0))
		tone = MOODS[mood][0]*amount + tone*lively
		var delta := -1.45
		if last:
			if question:
				delta = 6*amount
			elif p == ",":
				delta = 1.1
			elif trail:
				delta = -3.3
			if mood == "Curious":
				delta += 2.7*amount
		else:
			delta = -0.42+rnd.signed()*scale*1.8
		var d: float = x.length*0.001/rate*(1.24 if last else 1.0)*(1+0.14*rnd.signed()+0.06*accent+cap*0.16)
		if not last:
			d = minf(d, times[groups[j+1].index]-t) + x.blend*0.001/rate
		var gain := 0.77+rnd.signed()*0.105+accent*0.08+amount*(cap*0.26+(0.1 if shout else 0.0))
		var join := "air"
		if j > 0 and g.kind != 0:
			join = "catch" if g.kind == 1 else ("glide" if g.kind < 6 else "soft")
		events.append({"v":g.v, "index":g.index, "t":t, "d":d, "start":tone, "end":tone+delta*lively,
			"bend":(0.55+rnd.signed()*0.85)*lively, "join":join, "gain":gain*(0.9-0.54*pos if trail else 1),
			"grit":MOODS[mood][3]*amount, "shake":0.59*amount if mood=="Terrified" else 0.0})

func _finish(rnd: MumblishRandom) -> void:
	var previous := "mm"
	var end := 0.0
	for e in events:
		e.d = clampf(e.d, 0.032, 3.6)
		e.prev = previous if e.t-end < 0.075 else "mm"
		e.seed = rnd.next()
		previous = e.v
		end = e.t+e.d
		duration = maxf(duration, end)
	duration += 0.043
