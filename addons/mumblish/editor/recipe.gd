@tool
class_name MumblishBankRecipe
extends Resource

@export var generation_version := 1
@export var bank_id := Crypto.new().generate_random_bytes(16).hex_encode()
@export var bank_seed := 1
@export var slots: Array[Dictionary]:
	set(value):
		slots = value
		for slot in slots:
			slot.bases = MumblishVoiceBank.frequencies(slot.voice.pitch)
@export var next_id := 1
@export var reactions := MumblishReaction.presets()
@export var destination := ""
@export var baked: Dictionary

static func create(value: int = 1, count: int = 16) -> MumblishBankRecipe:
	var recipe := MumblishBankRecipe.new()
	recipe.bank_seed = value
	recipe.resize(count)
	return recipe

func fork() -> MumblishBankRecipe:
	var copy := duplicate(true) as MumblishBankRecipe
	copy.bank_id = Crypto.new().generate_random_bytes(16).hex_encode()
	copy.destination = ""
	copy.baked = {}
	return copy

func resize(count: int) -> void:
	while slots.size() < maxi(count,1):
		var id := "slot-%02d" % next_id
		slots.append({"id":id,"label":"Voice %02d" % next_id,"locked":false,"roll":0})
		next_id += 1
		generate(slots.size()-1, _seed(slots[-1]))
	for i in range(slots.size()-1,-1,-1):
		if slots.size() <= maxi(count,1):
			break
		if not slots[i].locked:
			slots.remove_at(i)

func move(index: int, to: int) -> void:
	if to >= 0 and to < slots.size():
		var slot := slots[index]
		slots.remove_at(index)
		slots.insert(to,slot)

func _seed(slot: Dictionary) -> int:
	return MumblishRandom.fnv("%d:%s:%d" % [bank_seed,slot.id,slot.roll])

func reroll(index: int) -> void:
	var slot := slots[index]
	if not slot.locked:
		slot.roll += 1
		generate(index,_seed(slot))

func regenerate() -> void:
	for i in slots.size():
		reroll(i)

func generate(index: int, identity: int) -> void:
	var slot := slots[index]
	slot.seed = identity & 0xffffffff
	var rnd := MumblishRandom.new(identity)
	var register := rnd.unit()
	var pace := rnd.signed()
	var texture := rnd.unit()
	var wobble := rnd.unit()
	var pitch := floori(96*pow(2,1.27*register)+0.5)
	var tract := floori(108-15*register+9*rnd.signed()+0.5)
	var rate := floori(99+12*pace+5*rnd.signed()+0.5)
	var length := floori(173-24*pace+22*rnd.signed()+0.5)
	slot.voice = {"pitch":pitch, "tract":tract, "clarity":floori(53.5+45*rnd.unit()),
		"air":floori(4.5+24*rnd.unit()), "rasp":floori(3.5+43*pow(texture,1.35))}
	slot.defaults = {"pitchCents":0, "rate":rate, "length":length, "variation":floori(13.5+43*rnd.unit()),
		"vibRate":floori(20.5+42*rnd.unit())/10.0, "vibDepth":floori(4.5+33*wobble*wobble),
		"attack":floori(25.5-7*pace+9*rnd.signed()), "release":floori(55.5-12*pace+15*rnd.signed()),
		"blend":floori(16.5+29*rnd.unit())}
	_sources(slot)

func edit(index: int, key: String, value: float) -> void:
	var slot := slots[index]
	if key in slot.voice:
		slot.voice[key] = int(value)
		_sources(slot)
	elif key == "vibRate":
		slot.defaults[key] = snappedf(value,0.1)
	else:
		slot.defaults[key] = int(value)

static func _sources(slot: Dictionary) -> void:
	var x: Dictionary = slot.voice
	slot.bases = MumblishVoiceBank.frequencies(x.pitch)
	slot.seeds = {}
	for register: String in slot.bases:
		var hz: float = slot.bases[register]
		var freq := str(int(hz)) if hz == floor(hz) else JSON.stringify(hz,"",true,true)
		for v: String in MumblishVoiceBank.VOWELS:
			var text := "%s_%d_%d_%d_%d_human_%s" % [freq,x.tract,x.clarity,x.air,x.rasp,v]
			slot.seeds[register+"-"+v] = MumblishRandom.fnv(text)
