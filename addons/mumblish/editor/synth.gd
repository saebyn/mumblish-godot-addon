@tool
class_name MumblishSynth
extends RefCounted

const VERSION := 2
const FORMANTS := {
	"ah":[750,1160,2520], "eh":[545,1820,2530], "ee":[285,2280,3040], "oh":[510,865,2460],
	"ooh":[315,800,2220], "uh":[485,1390,2470], "ih":[395,1920,2610], "mm":[255,1080,2200]
}
const SR := 24000.0
const FRAMES := 28800

const NEUTRAL := [395,1320,2360]
const BANDWIDTH := [95,125,165,265]

## Returns little-endian signed PCM16, for both draft audition and disk.
static func bake(voice: Dictionary, vowel: String, pitch: float, sample_seed: int) -> PackedByteArray:
	var rnd := MumblishRandom.new(sample_seed)
	var breath: float = voice.air * 0.01
	var rasp: float = voice.rasp * 0.01
	var clarity: float = 1.0 if vowel == "mm" else voice.clarity * 0.01
	var tract: float = 100.0 / voice.tract
	# Four damped resonances in series. Keep their history across pulses so
	# breath and voicing pass through the same mouth, even as it moves.
	var base := PackedFloat64Array([0,0,0,3460*tract])
	var radius := PackedFloat64Array()
	for k in 4:
		if k < 3:
			base[k] = lerpf(NEUTRAL[k],FORMANTS[vowel][k],clarity)*tract
		radius.append(exp(-PI*(BANDWIDTH[k]+45*breath)/SR))
	var feedback := PackedFloat64Array([0,0,0,0])
	var previous := PackedFloat64Array([0,0,0,0])
	var older := PackedFloat64Array([0,0,0,0])
	var out := PackedFloat32Array()
	out.resize(FRAMES)
	var phase := 1.0
	var f0 := 0.0
	var pressure := 0.0
	var drift := 0.0
	var jaw := 0.0
	var strength := 0.0
	var closing := 0.0
	var last_flow := 0.0
	var last_output := 0.0
	var brightness := 0.0 if vowel == "mm" else 4.0 + 9.0*smoothstep(1450,2200,base[1])
	var energy := 0.0
	for i in FRAMES:
		if phase >= 1.0:
			phase -= 1.0
			var t := i / SR
			pressure = 0.88*pressure + 0.12*rnd.signed()
			drift = 0.92*drift + 0.08*rnd.signed()
			jaw += 0.10*(pressure-jaw)
			f0 = pitch * (1 - 0.06*exp(-72*t) + 0.025*drift + (0.003+0.019*rasp)*rnd.signed())
			strength = 1 + 0.35*pressure + (0.02+0.16*rasp)*rnd.signed()
			closing = 0.15 + 0.09*breath - 0.045*pressure + 0.012*rnd.signed()
			for k in 4:
				var hz := base[k]
				if k == 0:
					hz *= 1 + 0.12*jaw - 0.09*exp(-17*t)
				elif k == 1:
					hz *= 1 - 0.06*jaw + 0.025*exp(-17*t)
				feedback[k] = 2*radius[k]*cos(TAU*hz/SR)
		# Smooth opening and a faster closure. The change in airflow excites
		# the tract; turbulence is strongest while the folds are open.
		var flow := 0.0
		if phase < 0.42:
			flow = 0.5 - 0.5*cos(PI*phase/0.42)
		elif phase < 0.42+closing:
			flow = cos(0.5*PI*(phase-0.42)/closing)
		var z := strength*(flow-last_flow)*SR/pitch
		last_flow = flow
		z += breath*rnd.signed()*(0.7+3.0*flow)
		for k in 4:
			var r2 := radius[k]*radius[k]
			z = (1-feedback[k]+r2)*z + feedback[k]*previous[k] - r2*older[k]
			older[k] = previous[k]
			previous[k] = z
		# A little extra high-frequency radiation keeps front vowels distinct.
		var raw := z
		z += brightness*(raw-last_output)
		last_output = raw
		out[i] = z
		energy += z*z
		phase += f0 / SR
	var gain := 0.16 / sqrt(energy/FRAMES)
	var pcm := PackedByteArray()
	pcm.resize(FRAMES*2)
	for i in FRAMES:
		var fade := smoothstep(0,320,i) * smoothstep(0,720,FRAMES-1-i)
		pcm.encode_s16(2*i, floori(tanh(out[i]*gain*fade)*32767 + 0.5))
	return pcm
