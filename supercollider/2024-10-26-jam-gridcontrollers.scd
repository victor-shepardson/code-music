(
s.options.numInputBusChannels = 8;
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

"OMP_NUM_THREADS".setenv("1");

~mix_bus.scope

s.waitForBoot{
	// NN.load(\gtr, "/Users/victor/rave-models/017-gtr-dry_5288379926_streaming_norm.ts");

	~dir = "/Users/victor/";
	~samples = [

	].collect{ |samp| Buffer.read(s, ~dir+/+samp)};

	~dry_bus = Bus.audio(s, 1);
	~mix_bus = Bus.audio(s, 7);
	~rec_bus = Bus.audio(s, 7);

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
		var fader_dry = \fader_dry.kr(0).clip(0,1).lag(0.01);
		var fader_1 = \fader_1.kr(0).clip(0,1).lag(0.01);
		var fader_2 = \fader_2.kr(0).clip(0,1).lag(0.01);
		var fader_3 = \fader_3.kr(0).clip(0,1).lag(0.01);

		var fdry = \fdry.kr(500);
		var f1= \f1.kr(300);
		var f2= \f2.kr(800);
		var f3= \f3.kr(2000);

		var in = In.ar(~mix_bus.index, ~mix_bus.numChannels);

		var fade = { arg inp, fader, fc; LPF.ar(HPF.ar(inp,
			(1-fader)*fc+20), fader.pow(2)*(20000-fc)+fc
		) * fader};

		var dry = fade.(in[0], fader_dry, fdry);
		var s1 = fade.(in[1..2], fader_1, f1);
		var s2 = fade.(in[3..4], fader_2, f2);
		var s3 = fade.(in[5..6], fader_3, f3);

		// TODO spectral limiting / compression

		Out.ar(~rec_bus.index, Limiter.ar([dry]++s1++s2++s3));

		dry = Pan2.ar(dry);
		Limiter.ar(dry + s1 + s2 + s3);
	}).play;

	MIDIIn.connectAll;

	// t = Date.localtime.rawSeconds;
	// ~loc = 0!16;

	// track controller state
	~ctrlstate = IdentityDictionary();

	MIDIdef.cc(\encoders, {
		arg val, num, chan, src;
		var key = [\cc, num, chan].asSymbol;
		var lastval = ~ctrlstate[key];
		// bool which is true if encoder turned clockwise
		var cw = ((val==127) && (lastval==127) || (val > (lastval?0)));
		var inc = cw.if{1}{-1}*0.03;
				var set = { |n,k,v| Ndef(\synth).set(k.postln, v.postln) };

		~ctrlstate.put(key, val);
		// [\cc, val, num, chan].postln;
		switch(num)
		//encoders(first column)
		{32}{}
		{36}{}
		{40}{}
		{44}{}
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
		var set = { |n,k,v| Ndef(\synth).set(k.postln, v.postln) };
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
		var set = { |n,k,v| Ndef(\synth).set(k.postln, v.postln) };
		// [\cc, val, num, chan].postln;
		switch(num)
		//pots
		{32}{
			// set.(\synth, \delay, (val/127).pow(2)+0.1)
		}
		{33}{set.(\synth, \idx1, (val/127).pow(2)*8000)}
		{34}{set.(\synth, \idx2, (val/127).pow(2)*8000)}
		{35}{set.(\synth, \idx3, (val/127).pow(2)*8000)}
		//faders
		{36}{Ndef(\mixer).set(\fader_dry, val/127)}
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
~rec2.record(bus:s.options.numOutputBusChannels+2, numChannels:2);

(
~rec1.stopRecording;
~rec2.stopRecording;
)

(
Ndef(\synth, {
	var y1, y2, y3;
	var x = In.ar(~dry_bus);
	var gate;

	var y1_ = Ndef.ar(\synth)[0..1];
	var y2_ = Ndef.ar(\synth)[2..3];
	var y3_ = Ndef.ar(\synth)[4..5];

	var ff = \ff.kr(2, 0.05);

	y1_ = DelayC.ar(y1_, 1, 2.pow(Limiter.ar(y1_*32))*0.001);
	y2_ = DelayC.ar(y2_, 1, Limiter.ar(y2_*32)*0.001);
	y3_ = DelayC.ar(y3_, 1, Limiter.ar(y3_*32)*0.001);


	gate = (0-(Amplitude.ar(x, attackTime:0.03, releaseTime:0.1).ampdb+50)).dbamp.clip(0,1);

	// gate.poll;

	/*y1 = Blip.ar([220,330] + (\idx1.kr(1000, 0.01)*y1_), 800*y2_)*0.1;
	y2 = Blip.ar([275,440] + (\idx2.kr(1000, 0.01)*y2_), 800*y1_)*0.1;
	y3 = Limiter.ar(WhiteNoise.ar*1e-3+FreqShift.ar(y1_, y3_*\idx3.kr(1000, 0.01)));
	*/

/*	y1 = Limiter.ar(CombC.ar(
		Blip.ar([7.5,7.333]*2.pow(y3_*8), 4000),
		1,1/([555*(1+ff),555/(1+ff)]+(y1_*\idx1.kr(1000, 0.01))).clip(11, 20000).lag(0.03), 0.2));
	y2 = Limiter.ar(Formlet.ar(
		Blip.ar([0.99,0.51]*2.pow(y1_*8), 4000),
		([333/(1+ff),333*(1+ff)]+(y2_*\idx2.kr(1000, 0.01))).clip(11, 20000).lag(0.03), 0.05, 0.3));
	y3 = Limiter.ar(CombC.ar(
		Blip.ar([11.5,11.51]*2.pow(y2_*8), 4000),
		1, 1/([777/(1+ff),777*(1+ff)]+(y3_*\idx3.kr(1000, 0.01))).clip(11, 20000).lag(0.03), -0.3));*/

	/*y1 = Limiter.ar(CombC.ar(
		Saw.ar([33.5,33.333]*2.pow(y3_*0.125), 4000),
		1,1/([111*(1+ff),111/(1+ff)]+(y1_*\idx1.kr(1000, 0.01))).clip(11, 20000).lag(0.03), 0.2));
	y2 = Limiter.ar(Formlet.ar(
		Blip.ar([7.99,7.51]*2.pow(y1_*1), 4000),
		([222/(1+ff),222*(1+ff)]+(y2_*\idx2.kr(1000, 0.01))).clip(11, 20000).lag(0.03), 0.05, 0.3));
	y3 = Limiter.ar(CombC.ar(
		SinOsc.ar([11.5,11.51]*2.pow(y2_*1), 4000),
		1, 1/([777/(1+ff),777*(1+ff)]+(y3_*\idx3.kr(1000, 0.01))).clip(11, 20000).lag(0.03), -0.3));*/

	y1 = BMoog.ar(
		HPF.ar(Blip.ar(y2_*[7,8],1000)+FreqShift.ar(y1_, y1_*\idx1.kr(1, 0.01)), 30),
		500*2.pow(y1_)
	).softclip;
	y2 = BMoog.ar(
		HPF.ar(Blip.ar(y3_*[9,10],1000)+FreqShift.ar(y2_, y3_*\idx2.kr(1, 0.01)), 30),
		3000*2.pow(y3_)
	).softclip;
	y3 = BMoog.ar(
		HPF.ar(Blip.ar(y1_*[11,12],1000)+FreqShift.ar(y3_, y2_*\idx3.kr(1, 0.01)), 30),
		8000*2.pow(y2_)
	).softclip;

	y1++y2++y3;
}).fadeTime_(0.05).play(
	~mix_bus.index+1, 6,
	nil,false,nil,nil,\addToHead

);
)

Ndef(\synth).set(\idx, 1000)


Ndef(\synth).release
