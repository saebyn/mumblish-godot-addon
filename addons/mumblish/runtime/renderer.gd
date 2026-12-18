@tool
class_name MumblishRenderer
extends RefCounted

const SR := 24000.0

static func quantize(pcm: PackedFloat32Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(pcm.size()*2)
	for i in pcm.size():
		bytes.encode_s16(i*2, floori(clampf(pcm[i],-1,1)*32767+0.5))
	return bytes

static func wav(bytes: PackedByteArray) -> AudioStreamWAV:
	var audio := AudioStreamWAV.new()
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate = int(SR)
	audio.data = bytes
	return audio

static func register_for(e: Dictionary) -> String:
	return "high" if (e.start+e.end)*0.5 + e.bend >= 3.5 else "normal"

static func _at(src: PackedByteArray, pos: float) -> float:
	var j := int(pos)
	return lerpf(src.decode_s16(2*j), src.decode_s16(2*j+2), pos-j) / 32767.0

static func _sample(e: Dictionary, x: Dictionary, data: Dictionary) -> PackedFloat32Array:
	var register := register_for(e)
	var src: PackedByteArray = data.samples[register+"-"+e.v]
	var base: float = data.bases[register]
	var pitch: float = data.bases.normal
	var cents: float = x.pitchCents * 0.01
	var vib: float = x.vibDepth * 0.01
	var speed: float = TAU * x.vibRate
	var start: float = e.start
	var delta: float = e.end - start
	var bend: float = 4 * e.bend
	var depth: float = e.shake
	var duration: float = e.d
	var onset: float = e.t
	var buf := PackedFloat32Array()
	buf.resize(ceili(duration * SR))
	var pos := 1200.0
	# Gentle roll-off after resampling, independent of pitch and register.
	# Keep one filter per vowel, continuous through the loop crossfade.
	var softened := 0.0
	for i in buf.size():
		if pos >= 26400:
			pos -= 20640
		var value := _at(src, pos)
		if pos > 24480:
			value = lerpf(value, _at(src, pos-20640), smoothstep(24480,26400,pos))
		softened += 0.55 * (value-softened)
		buf[i] = softened
		var u := float(i)/buf.size()
		var t := u*duration
		var semi := start + delta*u + bend*u*(1-u) + vib*sin(speed*(t+onset))
		semi += depth*sin(39*t+1.3*sin(12*t)) - 1.1*exp(-72*t)
		pos += clampf(pitch * pow(2, (semi+cents)/12), 54, 800) / base
	return buf

static func render(score: MumblishScore, delivery: Dictionary, data: Dictionary,
		cancelled: Semaphore = null) -> PackedFloat32Array:
	var pcm := PackedFloat32Array()
	pcm.resize(ceili(score.duration * SR))
	var loud := 0.0
	for e in score.events:
		if cancelled and cancelled.try_wait():
			return PackedFloat32Array()
		var start := floori(e.t*SR)
		var buf := _sample(e, delivery, data)
		var energy := 0.0
		for y in buf:
			energy += y*y
		var gain: float = e.gain * 0.29 / (sqrt(energy / buf.size()) + 0.015)
		loud = maxf(loud, e.gain)
		var d: float = e.d
		var attack := minf(d*0.36, 0.011 if e.join=="catch" else delivery.attack*0.001*1.25)
		var release := minf(d*0.55, delivery.release*0.001*(1.5 if e.join=="air" else 1.0)+d*0.095)
		var shake: float = e.shake
		var onset: float = e.t
		# Shape one breath across the whole event, even when the source loops.
		# Short syllables need less movement and catches peak almost immediately.
		var crest := 0.08 if e.join=="catch" else 0.28
		var contour := 0.5 + 0.5*smoothstep(0.12,0.40,d)
		for j in buf.size():
			var u := float(j)/buf.size()
			var t := u*d
			var a := smoothstep(0,attack,t) * smoothstep(0,release,d-t)
			var rise := smoothstep(0,crest,u)
			var fall := smoothstep(crest,0.94,u)
			a *= 1.0 - contour*(0.30*(1.0-rise) + 0.42*fall)
			a *= 1 + shake*0.24*sin(40*t) + 0.028*sin(29*(onset+t))
			pcm[start+j] += buf[j]*gain*a
	for i in pcm.size():
		if cancelled and i%2400==0 and cancelled.try_wait():
			return PackedFloat32Array()
		pcm[i] = tanh(pcm[i]*0.54)
	level(pcm, 0.132*minf(1.07, 0.46+0.54*loud))
	return pcm

## Gate quiet 100 ms windows so adding a pause doesn't boost the line.
static func level(pcm: PackedFloat32Array, target: float) -> void:
	var slow := 0.0
	var lp := 0.0
	var energy := 0.0
	var peak := 0.0
	var blocks := PackedFloat64Array()
	for i in pcm.size():
		var v := pcm[i]
		slow += 0.025 * (v-slow)
		lp += 0.36 * (v-lp)
		var y := v-slow+0.62*(v-lp)
		energy += y*y
		peak = maxf(peak, absf(v))
		if (i+1)%2400 == 0 or i == pcm.size()-1:
			blocks.append(energy/2400)
			energy = 0
	var gate: float = Array(blocks).max()*0.025
	var sum := 0.0
	var n := 0
	for b in blocks:
		if b > gate:
			sum += b
			n += 1
	var gain := minf(target/sqrt(sum/maxi(n,1)+1e-12), 0.95/(peak+1e-9))
	for i in pcm.size():
		pcm[i] *= gain
