extends SceneTree

const VOICE := {"pitch":138, "tract":103, "clarity":95, "air":8, "rasp":38}
const LINE := "The moon is bright, are you awake?"
var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/voice.json"))
var failures := 0
var checks := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func _initialize() -> void:
	create_timer(30).timeout.connect(func() -> void: quit(1))
	_run.call_deferred()

func _run() -> void:
	var high: Dictionary = fixture.sources.high
	var ah := MumblishSynth.bake(VOICE,"ah",high.baseHz,high.sampleSeeds.ah)
	# Alternating loud/soft pulses put a spurious tone halfway between
	# harmonics 3 and 4, right in the strongest resonance of this vowel.
	var buzz := tone_power(ah,3.5*high.baseHz)
	var voiced := tone_power(ah,3*high.baseHz)+tone_power(ah,4*high.baseHz)
	check(voiced > 0.0001 and buzz < voiced*0.0025, "high ah: suppress the half-harmonic buzz")
	var ee := MumblishSynth.bake(VOICE,"ee",high.baseHz,high.sampleSeeds.ee)
	var bright := tone_power(ee,10*high.baseHz)+tone_power(ee,11*high.baseHz)
	check(bright > 0.001*tone_power(ee,high.baseHz),"high ee: keep the upper vowel resonance audible")
	var pcm := MumblishSynth.bake(VOICE, "ah", 138.0, 3813968782)
	# Synth v2 and performance reference points from an independent render.
	check(pcm.size() == 57600 and pcm.decode_s16(3800) == 705
		and pcm.decode_s16(56600) == 425, "7910 / normal ah: reference PCM16")
	held_vowel()
	var score := MumblishScore.dialogue(LINE, fixture.defaults, 4217)
	var onsets: PackedStringArray
	for event in score.events:
		onsets.append("%s@%d" % [event.v, roundi(event.t * 1000)])
	check(score.chars.size() == 34 and " ".join(onsets) ==
		"eh@122 ooh@266 ih@458 ih@698 ah@1121 eh@1217 ee@1313 ah@1505 ah@1601 eh@1697", "Human phrasing")
	check(absf(score.events[4].bend - 1.3753421977) < 1e-5
		and score.events[9].seed == 2393042033, "take controls and draw order")
	var bank := test_bank()
	var audio := MumblishRenderer.render(score, fixture.defaults, bank.samples_for("slot-01"))
	var original := bank.create_profile("slot-01")
	var repeat := MumblishScore.dialogue(LINE,original.delivery,4217)
	var another := MumblishScore.dialogue(LINE,original.delivery,4218)
	check(repeat.events==score.events and another.events!=score.events
		and original.delivery==fixture.defaults,"replay and new take preserve identity")
	check_audio(audio, 46407, [0,-742,-3221,7121,707,-2608,0,0,-7992,-1365,3469,-231,-6893,-77], "line")
	var cry := MumblishScore.reaction(bank.reactions.Terrified, fixture.defaults, 4217)
	check(bank.reactions.size() == 11 and cry.events[1].t < cry.events[0].t+cry.events[0].d, "signed beat overlap")
	check_audio(MumblishRenderer.render(cry, fixture.defaults, bank.samples_for("slot-01")),
		33919, [909,-5681,-579,-10042,5179,3765,-3319,-1131,-5352,648], "sustained high cry")
	# The default gesture only reaches the crossfade. Sustain the middle
	# beat long enough to check the fractional cursor after wrapping.
	var long_cry := bank.reactions.Terrified.duplicate(true) as MumblishReaction
	long_cry.beats[1].ms = 2200
	var sustained := MumblishScore.reaction(long_cry,fixture.defaults,4217)
	var loop := MumblishRenderer.render(sustained,fixture.defaults,bank.samples_for("slot-01"))
	check(loop.size()==62581 and absi(roundi(loop[43200]*32767)+4596)<=2
		and absi(roundi(loop[46800]*32767)-70)<=2,"sustained high cry after wrap")
	var profile := bank.create_profile(&"slot-01", 205)
	var saved := profile.to_dict()
	var restored := MumblishVoiceProfile.from_dict(bytes_to_var(var_to_bytes(saved)))
	check(restored.to_dict() == saved, "profile 205 survives host save")
	var expected := {"pitchCents":25,"rate":97,"length":150,"variation":54,"vibRate":2.1,
		"vibDepth":9,"attack":18,"release":42,"blend":39}
	for key in expected:
		check(restored.delivery[key] == expected[key], "profile 205: "+key)
	check(bank.create_profile("slot-01", 0).delivery != bank.create_profile("slot-01").delivery,
		"delivery zero is distinct from omitted")
	await players(bank, 1)
	await players(bank, 4)
	await players(bank, 6)
	var interrupted := MumblishPlayer.new()
	root.add_child(interrupted)
	interrupted.bank = bank
	var cast_profile := bank.create_profile("slot-01")
	interrupted.speak("ala ".repeat(400),cast_profile,123)
	interrupted.react("Startled",cast_profile,124)
	await create_timer(0.16).timeout
	check(interrupted.current_score!=null and interrupted.current_score.chars.is_empty(),
		"short replacement does not queue behind a minute-long line")
	interrupted.free()
	check(MumblishRenderer.register_for({"start":3,"end":4,"bend":0})=="high"
		and MumblishRenderer.register_for({"start":3,"end":4,"bend":-0.00001})=="normal", "register boundary")
	for case in [["Shh... 123!",48,0], [LINE,10,10], ["A bee, oo! 👨‍👩‍👧‍👦 Rrr… Crème?",48,5]]:
		var s := MumblishScore.dialogue(case[0],fixture.defaults,4217,"Calm",80,case[1])
		check(s.events.size()==case[2], "vowel groups: "+case[0])
		var out := MumblishRenderer.render(s,fixture.defaults,bank.samples_for("slot-01"))
		match case[2]:
			0: check(out.count(0.0)==out.size(), "silent")
			10: check_audio(out,17223,[7551,-11576,0,-5135,4093],"fast")
			5: check(s.chars.size()==24 and s.events[-1].index==22,"Unicode indices")
	var player := MumblishPlayer.new()
	root.add_child(player)
	player.bank = bank
	check(bank.create_profile("missing")==null and not bank.last_error.is_empty(),"unknown slot")
	profile.bank_id = "different"
	check(player.speak(LINE,profile)!=OK and "bank" in player.last_error,"reject foreign profile")
	bank.slots["slot-01"].samples.erase("high-ah")
	check(player.react("Startled",restored)!=OK and "high-ah" in player.last_error,"missing sample")
	player.free()
	recipes()
	var cast := MumblishBankRecipe.create(1,6)
	var cache := {}
	for i in 6:
		cast.generate(i,[7910,7914,7908,7911,7912,7913][i])
	for count in [4,6]:
		var plan := MumblishAudition.panic(cast.slots.slice(0,count),cast.reactions,4217)
		var mix := MumblishPreview.render(plan,cache)
		var points := [3111,2420,6054,3972,-7142,4299,4453,4976,-1784,3284,-1102,1581,0] if count==4 else \
			[2696,2097,5245,3441,-3579,6005,461,5029,-2210,2845,-955,1370,0]
		check_audio(mix,41777,points,"panic %d" % count)
	var example := load("res://demo/main.tscn") as PackedScene
	check(example!=null,"runnable example")
	if example:
		var scene := example.instantiate()
		root.add_child(scene)
		scene.speak()
		await create_timer(0.4).timeout
		check(scene.speaker.current_score!=null,"example speaks")
		scene.interrupt()
		await create_timer(0.1).timeout
		check(scene.speaker.current_score==null,"interrupt clears score")
		scene.free()
	print("%d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))

func held_vowel() -> void:
	# A steady source with equal parts body and edge isolates the performance
	# from the changing colour and pressure of a particular baked voice.
	var source := PackedFloat32Array()
	source.resize(28800)
	for i in source.size():
		var phase := TAU*400*i/24000.0
		source[i] = 0.2*(sin(phase)+sin(10*phase))
	var data := {"bases":{"normal":138.0},"samples":{"normal-ah":MumblishRenderer.quantize(source)}}
	var delivery: Dictionary = fixture.defaults.duplicate()
	delivery.variation = 0
	delivery.vibDepth = 0
	var gesture := MumblishReaction.new()
	gesture.beats.append(MumblishReaction.beat("ah",1100,0,0,0,85))
	var score := MumblishScore.reaction(gesture,delivery,4217)
	var sound := MumblishRenderer.render(score,delivery,data)
	var pcm := MumblishRenderer.quantize(sound)
	var balance := tone_power(pcm,4000)/tone_power(pcm,400)
	check(balance>0.25 and balance<0.65,"held vowel: soften the edge without losing the upper partial")
	var beat := score.events[0]
	var early := window_rms(sound,beat,0.06,0.12)
	var peak := window_rms(sound,beat,0.25,0.35)
	var late := window_rms(sound,beat,0.72,0.80)
	check(early<0.85*peak and early>0.6*peak,"held vowel: swell after the initial attack")
	check(late<0.78*peak and late>0.55*peak,"held vowel: ease back before release")

func window_rms(sound: PackedFloat32Array, beat: Dictionary, start: float, end: float) -> float:
	var first := roundi((beat.t+beat.d*start)*24000)
	var last := roundi((beat.t+beat.d*end)*24000)
	var energy := 0.0
	for i in range(first,last):
		energy += sound[i]*sound[i]
	return sqrt(energy/(last-first))

func tone_power(pcm: PackedByteArray, hz: float) -> float:
	var re := 0.0
	var im := 0.0
	for i in range(2400,24000):
		var angle := TAU*hz*i/24000.0
		var value := pcm.decode_s16(2*i)/32767.0
		re += value*cos(angle)
		im += value*sin(angle)
	return (re*re+im*im)/(21600.0*21600.0)

func test_bank() -> MumblishVoiceBank:
	var bank := MumblishVoiceBank.new()
	bank.bank_id = "fixture"
	var samples := {}
	for register: String in fixture.sources:
		var source: Dictionary = fixture.sources[register]
		for v: String in source.sampleSeeds:
			var pcm := MumblishSynth.bake(VOICE, v, source.baseHz, source.sampleSeeds[v])
			samples[register+"-"+v] = MumblishRenderer.wav(pcm)
	bank.slots["slot-01"] = {"voice":VOICE, "defaults":fixture.defaults, "samples":samples,
		"bases":{"normal":138.0, "high":206.76637660898206}}
	return bank

func check_audio(pcm: PackedFloat32Array, length: int, points: Array, label: String) -> void:
	check(pcm.size() == length, "%s length %d" % [label,pcm.size()])
	if pcm.size() != length:
		return
	for i in points.size():
		var sample := roundi(pcm[1900+3300*i]*32767)
		check(absi(sample-points[i]) <= 2, "%s point %d: %d vs %d" % [label,i,sample,points[i]])

func players(bank: MumblishVoiceBank, count: int) -> void:
	var profile := bank.create_profile("slot-01")
	var nodes: Array[MumblishPlayer]
	var starts: Array[int]
	var ends: Array[int]
	var then := Time.get_ticks_msec()
	for i in count:
		var player := MumblishPlayer.new() if i%2==0 else MumblishPlayer3D.new()
		root.add_child(player)
		nodes.append(player)
		player.bank = bank
		player.started.connect(func() -> void: starts.append(Time.get_ticks_msec()-then))
		player.finished.connect(func() -> void: ends.append(i))
		check(player.speak(LINE, profile, 4217) == OK, "accept line")
	while starts.size() < count and Time.get_ticks_msec()-then < 3000:
		await process_frame
	check(starts.size()==count and nodes[0].current_score.chars.size()==34, "audio started for all players")
	await create_timer(0.08).timeout
	check(nodes[0].get_playback_position()>0,"playback clock advances")
	print(count, " player(s) line start ms: ", starts)
	for player in nodes:
		player.react("Terrified",profile,0)
		player.stop()
		player.react("Startled",profile,4217)
	var abandoned := MumblishPlayer3D.new()
	root.add_child(abandoned)
	abandoned.bank = bank
	abandoned.started.connect(func() -> void: starts.append(-1))
	abandoned.speak(LINE, profile, 0)
	abandoned.free()
	await create_timer(0.8).timeout
	check(ends.size()==count and starts.size()==count*2 and not -1 in starts,
		"only replacement completes; no late callbacks on teardown")
	check(nodes[-1].current_score==null,"natural finish clears score")
	for player in nodes:
		player.free()

func recipes() -> void:
	var recipe := MumblishBankRecipe.create(0, 3)
	recipe.generate(0,7910)
	for key in VOICE:
		check(recipe.slots[0].voice[key] == VOICE[key],"generated "+key)
	for key in fixture.defaults:
		check(recipe.slots[0].defaults[key] == fixture.defaults[key],"generated "+key)
	var control := MumblishBankRecipe.create(0,3)
	control.reroll(1)
	recipe.edit(0,"air",22)
	recipe.slots[0].locked = true
	var favorite := recipe.slots[0].duplicate(true)
	recipe.regenerate()
	check(recipe.slots[1] == control.slots[1],"independent reroll stream")
	recipe.move(0,2)
	recipe.resize(1)
	var path := "user://mumblish-test.tres"
	check(ResourceSaver.save(recipe,path)==OK, "save recipe")
	var reopened := ResourceLoader.load(path,"",ResourceLoader.CACHE_MODE_IGNORE) as MumblishBankRecipe
	check(reopened.slots[0] == favorite and reopened.bank_id == recipe.bank_id, "locked identity saved")
	check(reopened.fork().bank_id != recipe.bank_id, "Save As has new bank id")
