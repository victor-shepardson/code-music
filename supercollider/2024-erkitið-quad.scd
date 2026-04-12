(
s.options.numInputBusChannels = 8;
s.options.numOutputBusChannels = 8;
s.options.hardwareBufferSize = 128;
// s.options.inDevice = "16A";
// s.options.outDevice = "16A";
s.options.numWireBufs = 2048;
s.options.memSize = 8192*32;
s.options.sampleRate = 48000;

s.options.inDevice = "K-Mix";
s.options.outDevice = "K-Mix";
// s.options.inDevice = "UMC404HD 192k";
// s.options.outDevice = "UMC404HD 192k";
// s.options.inDevice = "BlackHole 16ch";
// s.options.outDevice = "BlackHole 16ch";
// s.options.outDevice = "Macbook Pro Speakers";
// s.options.outDevice = "External Headphones";

// MIDIdef.trace(false)

"OMP_NUM_THREADS".setenv("1");

s.waitForBoot{
	NN.load(\wire, "/Users/victor/Library/CloudStorage/OneDrive-Menntaský/IIL (main archive)/Models/RAVE/077-erkitið-wire_d651625e8a_streaming_norm.ts");
	NN.load(\thorkell, "/Users/victor/Library/CloudStorage/OneDrive-Menntaský/IIL (main archive)/Models/RAVE/078-erkitið-thorkell_d651625e8a_streaming_norm.ts");

	~dir = "/Users/victor/";
	~samples = [

	].collect{ |samp| Buffer.read(s, ~dir+/+samp)};

	~dry_bus = Bus.audio(s, 1);
	~mix_bus = Bus.audio(s, 13);
	~rec_bus = Bus.audio(s, 13);

	SynthDef(\sample, { |buf, delay=0|
		var sound = PlayBuf.ar(
			1, buf, BufRateScale.kr(buf), doneAction: Done.freeSelf
		);
		sound = sound * EnvGen.kr(
			Env.asr(releaseTime:0.3), \gate.kr(1), doneAction: Done.freeSelf
		);
		Out.ar(~dry_bus, sound);
		// latency compensation for e.g. RAVE models
		sound = DelayN.ar(sound, 0.5, delay);
		Out.ar(~mix_bus, sound);
	}).add;

	// ~mix_bus.scope

	Ndef(\mixer, {
		var fader_0 = \fader_0.kr(0).clip(0,1).lag(0.01);
		var fader_1 = \fader_1.kr(0).clip(0,1).lag(0.01);
		var fader_2 = \fader_2.kr(0).clip(0,1).lag(0.01);
		var fader_3 = \fader_3.kr(0).clip(0,1).lag(0.01);

		var f0 = \f0.kr(700);
		var f1 = \f1.kr(300);
		var f2 = \f2.kr(50);
		var f3 = \f3.kr(2000);

		var in = In.ar(~mix_bus.index, ~mix_bus.numChannels);

		var fade = { arg inp, fader, fc; LPF.ar(HPF.ar(inp,
			(1-fader).pow(2)*(fc-20)+20), fader.pow(2)*(20000-fc)+fc
		) * fader};

		var s0 = fade.(in[0], fader_0, f0);
		var s1 = fade.(in[1..4], fader_1, f1);
		var s2 = fade.(in[5..8], fader_2, f2);
		var s3 = fade.(in[9..12], fader_3, f3);

		// TODO spectral limiting / compression

		Out.ar(~rec_bus.index, Limiter.ar([s0]++s1++s2++s3));

		// stereo
		s0 = s0!4 / 2;
		s1 = Mix(PanAz.ar(4, s1, [0,1,2,3], width:3));
		s2 = Mix(PanAz.ar(4, s2, [0,1,2,3], width:3));
		s3 = Mix(PanAz.ar(4, s3, [0,1,2,3], width:3));
		// s0 = Pan2.ar(s0);
		// s1 = Mix(Pan2.ar(s1, [-1, -0.3, 0.3, 1]));
		// s2 = Mix(Pan2.ar(s2, [-1, -0.3, 0.3, 1]));
		// s3 = Mix(Pan2.ar(s3, [-1, -0.3, 0.3, 1]));
		// TODO: quad
		////
		Limiter.ar(s0 + s1 + s2 + s3);
	}).play;

	MIDIIn.connectAll;

	// t = Date.localtime.rawSeconds;
	// ~loc = 0!16;

	// track controller state
	~ctrlstate = IdentityDictionary();

	~bias = 0!14;

	MIDIdef.cc(\encoders, {
		arg val, num, chan, src;
		var key = [\cc, num, chan].asSymbol;
		var lastval = ~ctrlstate[key];
		// bool which is true if encoder turned clockwise
		var cw = ((val==127) && (lastval==127) || (val > (lastval?0)));
		var inc = cw.if{1}{-1}*0.03;
		var set = { |n,k,v| Ndef(n).set(k.postln, v.postln) };

		~ctrlstate.put(key, val);
		// [\cc, val, num, chan].postln;
		switch(num)
		//encoders(first column)
		{32}{}
		{36}{}
		{40}{}
		{44}{
			//idea: turning up adds to a random walk,
			// turning down scales down
			cw.if{
				~bias = ~bias + ~bias.collect{gauss(0,0.2)};
			}{
				~bias = ~bias * 0.8;
			};
			// ~bias.postln;
			set.(\model, \bias, ~bias);
		}
		//encoders (second column)
		{33}{}
		{37}{}
		{41}{}
		{45}{set.(\synth, \ff, (val/127).pow(2)*8)}
		//encoders (third column)
		{34}{}
		{38}{}
		{42}{}
		{46}{}
		//encoders (fourth column)
		{35}{}
		{39}{}
		{43}{}
		{47}{}
		;
	},chan:0);
	MIDIdef.noteOn(\buttons, {
		arg val, num, chan, src;
		var set = { |n,k,v| Ndef(n).set(k.postln, v.postln) };
		// [\noteOn, val, num, chan].postln;
		switch(num)
		//encoder buttons (first column)
		{32}{}
		{36}{
			// (val>0).if{~voice!?(_.release); ~voice = Synth(\sample, [
				// \buf, ~samples[0], \delay, (2048*2)/48000])}
		}
		{40}{}
		{44}{}
		//
		//encoder buttons (second column)
		{33}{}
		{37}{}
		{41}{}
		{45}{}
		//encoder buttons (third column)
		{34}{}
		{38}{}
		{42}{}
		{46}{}
		//encoder buttons (fourth column)
		{35}{}
		{39}{}
		{43}{}
		{47}{}
	},chan:0);
	MIDIdef.cc(\controller, {
		arg val, num, chan, src;
		var set = { |n,k,v| Ndef(n).set(k.postln, v.postln) };
		// [\cc, val, num, chan].postln;
		switch(num)
		//pots
		{32}{
			// set.(\synth, \delay, (val/127).pow(2)+0.1)
		}
		{33}{set.(\synth, \idx1, (val/127).pow(2))}
		{34}{set.(\synth, \idx2, (val/127).pow(2))}
		{35}{set.(\synth, \idx3, (val/127).pow(2))}
		//faders
		{36}{Ndef(\mixer).set(\fader_0, val/127)}
		{37}{Ndef(\mixer).set(\fader_1, val/127)}
		{38}{Ndef(\mixer).set(\fader_2, val/127)}
		{39}{Ndef(\mixer).set(\fader_3, val/127)}
	},chan:12);
	MIDIdef.noteOn(\controllerbuttons, {
		arg val, num, chan, src;
		[\noteOn, val, num, chan].postln;
		switch(num)
		//buttons
		{40}{}
		{41}{}
		{42}{}
		{43}{~voice!?(_.release);}
	},chan:12);
	// NdefMixer(s);
	~rec1 = Recorder(s);
	~rec2 = Recorder(s);
};
)

~rec1.record(bus:~rec_bus.index, numChannels:~rec_bus.numChannels);
~rec2.record(bus:s.options.numOutputBusChannels, numChannels:5);

(
~rec1.stopRecording;
~rec2.stopRecording;
)

(
Ndef(\model, {
	var x, z;
	var bias = \bias.kr(0!14);
	// var in = \in.ar(0);
	var in = Mix(Ndef.ar(\mixer,2))/2;
	in = DelayC.ar(in, 0.2, (Amplitude.ar(in,0.03,0.03)*32).softclip*0.08+0.02);
	// var in = Mix(InFeedback.ar(~mix_bus.index, 7))/2;
	// var in = SinOsc.ar(12000)*0.1;
	// in = HPF.ar(in, 100);
	in = HPF.ar(in, 50);
	// in = LPF.ar(in, 5000);
	in = LPF.ar(in, 8000);
	in = Limiter.ar(in)/2;
	// z = NN(\thorkell, \encode).ar(WhiteNoise.ar*2.pow(-12)+in);
	z = NN(\wire, \encode).ar(WhiteNoise.ar*2.pow(-12)+in);
	z = z + bias;
	// x = NN(\thorkell, \decode).ar(z)*2;
	x = NN(\wire, \decode).ar(z)*2;
	// x = NN(\wire, \forward).ar(WhiteNoise.ar*2.pow(-12)+in)*2;
	// Amplitude.ar([in,x]).poll;
	// bias.poll;
	x
}).play(
	~mix_bus.index, 1,
	nil,false,nil,nil,\addToHead
);
)

(
var scale = [
	9/8,
	9/8,
	16/15,
	9/8,
	9/8,
	9/8,
	16/15,
];
var circ = [
	3/2,
	3/2
];
var hosc = { arg osc, scale, tun, degree;
	// intervals between
	var tave = 1;
	var scaleabs = scale.collect{ |item|
		var last = tave;
		tave = tave * item;
		last
	}.postln;

	var sb = LocalBuf.newFrom(scaleabs);

	var degree_intervals, ws, fs;

	var coords = [-1, 0, 1];
	var kernel = { |dist| (dist.abs.clip(0,1)*pi).cos+1/2};

	// var coords = [-1, 0, 1, 2];
	// var kernel = { |dist| ((dist.abs/1.5).clip(0,1)*1pi).cos+1/2};

	// var coords = [-2, -1, 0, 1, 2];
	// var kernel = { |dist| (dist.abs.clip(0,2)*0.5pi).cos+1/2};

	var arr = [[degree]];

	var val = arr.round + coords;
	var mix = kernel.(arr - val);
	// k x 1 x ...
	// need to re-order these arrays based on the index.
	// so the active voices don't move
	// between oscillators, causing sudden phase shift.
	// not possible to actually reorder sclang arrays based on the signal of course
	// instead can use a binary mixing matrix
	// feel like there should be a nicer way to do this...
	var mm = (val % coords.size - [(0..coords.size-1)]).abs<=0; // abs<=, because == doesn't work on ugens (?)
	// k x k
	val = Mix(val*mm);
	mix = Mix(mix*mm);
	// k x ...

	degree_intervals = (
		Index.ar(sb, val % scale.size)
		* tave.pow((val / scale.size).floor)
	);

	fs = degree_intervals * [tun];

	fs.shape.postln;

	// osc.(fs).poll;

	Mix(osc.(fs)*mix) / kernel.(coords).sum;
};
var thirdsosc = { |tun, degree| hosc.(
	// { |x| (Saw.ar(x/2)/4 + Blip.ar(x, 16) * 0.5pi).sin}, // nan why???
	{ |x| (Blip.ar(x, 16) * 0.5pi).sin},
	scale,
	tun,
	degree,
)};
var chordosc = { |tun, p1, p2| hosc.(
	thirdsosc.(_, p1),
	circ,
	tun,
	p2
)};

Ndef(\synth, {

	var y1, y2, y3;
	var x = In.ar(~dry_bus);
	var gate;

	var fb = Ndef.ar(\synth, 12);

	var y1_ = Sanitize.ar(fb[0..3]);
	var y2_ = Sanitize.ar(fb[4..7]);
	var y3_ = Sanitize.ar(fb[8..11]);

	var ff = \ff.kr(2, 0.05);

	var y1__ = Limiter.ar(FreqShift.ar(y1_, 0-ZeroCrossing.ar(y1_).lag(30e-3)));
	var y2__ = Limiter.ar(FreqShift.ar(y2_, 0-ZeroCrossing.ar(y2_).lag(30e-3)));
	var y3__ = Limiter.ar(FreqShift.ar(y3_, 0-ZeroCrossing.ar(y3_).lag(30e-3)));

	var idx1 = \idx1.kr(1, 0.01);
	var idx2 = \idx2.kr(1, 0.01);
	var idx3 = \idx3.kr(1, 0.01);

	// y1_ = DelayC.ar(y1_, 1, 2.pow(Limiter.ar(y1_*32))*0.001);
	// y2_ = DelayC.ar(y2_, 1, Limiter.ar(y2_*32)*0.001);
	// y3_ = DelayC.ar(y3_, 1, Limiter.ar(y3_*32)*0.001);

	// y1_ = LPF.ar(y1_, 100);
	// y2_ = LPF.ar(y2_, 100);
	// y3_ = LPF.ar(y3_, 100);

	gate = (0-(Amplitude.ar(
		x, attackTime:0.03, releaseTime:0.1
	).ampdb+50)).dbamp.clip(0,1);

	// gate.poll;

	// y1 = chordosc.(55!2, y1_, y2_);
	// y2 = chordosc.(110!2, y2__, y3__);
	// y3 = chordosc.(220!2, y3_, y1_);
	// y1 = Limiter.ar(chordosc.(55!2, ff+\idx1.kr(1, 0.01)*8*2.pow(y2__), \idx1.kr(1, 0.01)*3*2.pow(y3__)));
	y2 = Limiter.ar(chordosc.([55,66,77,88]*idx2*2.pow(y2__/16), idx2*4*(y1__*2).sin+ff, (y3__.reverse*2).sin));

	// y1 = Blip.ar([220,330] + (\idx1.kr(1000, 0.01)*y1_), 800*y2_)*0.1;
	// y2 = Blip.ar([275,440] + (\idx2.kr(1000, 0.01)*y2_), 800*y1_)*0.1;
	// y3 = Limiter.ar(WhiteNoise.ar*1e-3+FreqShift.ar(y1_, y3_*\idx3.kr(1000, 0.01)));


/*	y1 = Limiter.ar(CombC.ar(
		Blip.ar([7.5,7.333]*2.pow(y3_*8), 4000),
		1,1/([555*(1+ff),555/(1+ff)]+(y1_8000**\idx1.kr(1000, 0.01))).clip(11, 20000).lag(0.03), 0.2));
	y2 = Limiter.ar(Formlet.ar(
		Blip.ar([0.99,0.51]*2.pow(y1_*8), 4000),
		([333/(1+ff),333*(1+ff)]+(y2_*8000*\idx2.kr(1000, 0.01))).clip(11, 20000).lag(0.03), 0.05, 0.3));
	y3 = Limiter.ar(CombC.ar(
		Blip.ar([11.5,11.51]*2.pow(y2_*8), 4000),
		1, 1/([777/(1+ff),777*(1+ff)]+(y3_*8000*\idx3.kr(1000, 0.01))).clip(11, 20000).lag(0.03), -0.3));*/

	y1 = HPF.ar((CombC.ar(
		Saw.ar([2.25,2.333,2.5,2.667]*2.pow(y1__/4)),
		1, 1/([111*(1+ff),111/(ff*2+1),111*(ff*2+1),111/(ff+1)]+(2.pow(y3__)*8000*idx1)).clip(11, 20000).lag(2.pow(2*y3__)), y3__)+0.2).softclip,20);
	/*y2 = Limiter.ar(Formlet.ar(
		Blip.ar([13,12.99]*2.pow(y1_*0.5), 4000),
		([222/(1+ff),222*(1+ff)]+(y2_*8000*\idx2.kr(1/8, 0.01))).clip(11, 20000).lag(0.03), 0.05, 0.3));*/
	y3 = (CombC.ar(
		SinOsc.ar([1.5,1.51,1.53,1.56]*2.pow(y2_*2*idx3)),
		1, 1/([777/(1+ff),777*(1+ff),777*(ff/2+1),777/(ff/2+1)]+(y3__*8000*idx3)).clip(11, 20000).lag(0.03), -0.3
	)*2.pow(y1__/8)*(4*idx3+1)).sin;

	/*y1 = BMoog.ar(
		HPF.ar(Blip.ar(y2_*[7,8],1000)+FreqShift.ar(y1_, y1_*8000*\idx1.kr(1, 0.01)), 30),
		500*2.pow(y1_)
	).softclip;*/
	/*y2 = BMoog.ar(
		HPF.ar(Blip.ar(y3__*[11,21,23,30],1000)+FreqShift.ar(y2_, y1__*50*idx2), 20),
		100*2.pow(y1__*2)
	).sin;*/
	/*y3 = BMoog.ar(
		HPF.ar(Blip.ar(y1_*[11+ff,12-ff],1000)+FreqShift.ar(y3_, y2__*1000*\idx3.kr(1, 0.01)), 30),
		8000*2.pow(y2_)
	).softclip;
*/
	// y1.poll(10, \y1);
	// y2.poll(10, \y2);
	// y3.poll(10, \y3);

	Sanitize.ar(y1++y2++y3);
}).fadeTime_(0.05).play(
	~mix_bus.index+1, 12,
	nil,false,nil,nil,\addToHead

);
)

Ndef(\model).set(\in, Ndef(\synth));


Ndef(\synth).release


Ndef(\mixer).set(\fader_1, 0.2)
Ndef(\mixer).set(\fader_2, 0.2)
Ndef(\mixer).set(\fader_3, 0.2)
