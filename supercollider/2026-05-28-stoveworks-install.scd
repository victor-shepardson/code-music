// do resonators in SC

// coil sine sweep
// mode seeking sweep?


(
s.options.sampleRate = 48000;
s.options.numInputBusChannels = 8;
s.options.numOutputBusChannels = 8;
s.options.hardwareBufferSize = 64;
s.options.blockSize = 64;
s.options.inDevice =  "K-Mix";
s.options.outDevice = "K-Mix";
s.options.numWireBufs = 512;
s.options.memSize = 8192*256;

MIDIClient.init;
MIDIIn.connectAll;
~grid_src = MIDIClient.sources.detect { |e| e.device.containsi("Grid") };
~grid_src.notNil.if{
	MIDIdef.cc(\controller, {
		arg val, num, chan, src;
		var set = { |n,k,v| Ndef(n).set(k.postln, v.postln) };
		// [\cc, val, num, chan].postln;
		switch(num)
		//pots
		{32}{set.(\coil, \knob_0, val/127)}
		{33}{set.(\coil, \knob_1, val/127)}
		{34}{set.(\coil, \knob_2, val/127)}
		{35}{set.(\coil, \knob_3, val/127)}
		//faders
		{36}{set.(\coil, \fader_0, val/127)}
		{37}{set.(\coil, \fader_1, val/127)}
		{38}{set.(\coil, \fader_2, val/127)}
		{39}{set.(\coil, \fader_3, val/127)}
	},chan:0,srcID:~grid_src.uid);
	/*MIDIdef.noteOn(\controllerbuttons, {
	arg val, num, chan, src;
	[\noteOn, val, num, chan].postln;
	switch(num)
	//buttons
	{40}{}
	{41}{}
	{42}{}
	{43}{}
	},chan:0);*/
};

~csv_dir = PathName("/Users/victor/Library/CloudStorage/Dropbox/stoveworks/install-bells/csv");


~read_csv = {
	arg path;
	CSVFileReader.read(path).collect(_.collect(_.interpret))
	// .sort{ arg a, b; a[0] < b[0] }; // sort by frequency ascending
	.sort{ arg a, b; (a[1]*a[2]) > (b[1]*b[2]) }; // sort by power descending
};

~data = ~csv_dir.files.collect{
	arg path;
	(
		bell: path.fileNameWithoutExtension.asInteger,
		partials: ~read_csv.(path.fullPath),
	)
};

~data.sort{arg x,y; x[\bell]<y[\bell]};


/*~cumdelay = Dictionary();
~data.do{ |bell,i|
	var amp = bell[\partials].flop[1];
	var tau = bell[\partials].flop[2];
	~cumdelay[bell[\midi]] = [0] ++ (tau * (amp/amp.minItem).log).integrate
};*/

~partials = ~data.collect{ arg bell; bell[\partials].collect{ arg row;
	(
		channel: bell[\bell]-1,
		freq_mean: row[0],
		amp: row[1],
		tau: row[2],
		phi: row[3],
		freq: row[4],
		freq_std: row[5],
	)
}}.flatten();

~partials.sort{arg x,y; x[\freq]<y[\freq]};


s.waitForBoot{

	~synths = [];

	~record_bus = Bus.audio(s, 10);

	~synth_bus = Bus.audio(s, 2);

	~carillon_trig = Dictionary.with(*~data.collect{
		arg row;
		row[\bell] -> Bus.control(s, 1);
	});
	~play_bell = {arg channel, amp=1;
		var bus = ~carillon_trig[channel];
		bus.isNil.if{("no bell "++channel).postln}{bus.set(amp)};
	};
	Ndef(\carillon, {
		var sig = ~data.collect{
			arg bell;
			Klank.ar(`[
				bell[\partials].flop[4],
				bell[\partials].flop[1].sqrt/8,
				bell[\partials].flop[2] * (60).dbamp.log
			],
			WhiteNoise.ar*EnvGen.ar(Env.perc(0.002, 0), InTrig.kr(~carillon_trig[bell[\bell]].index))
			// + (FreqShift.ar(SoundIn.ar(0)*4, -0.3))
			); // noise w attack
		// ], T2A.ar(InTrig.kr(~carillon_trig[row[\midi]].index.postln))); // impulse
		};
		Out.ar(0, Limiter.ar(sig,0.25))
	});


	SynthDef(\grain, { arg chan, freq, amp, dur, gate=1;
		var sig = SinOsc.ar(freq) * EnvGen.ar(Env.sine(dur, amp), gate, doneAction:Done.freeSelf);
		Out.ar(chan, sig);
	}, [\ir,\ir,\ir,\ir,\kr]).add;
	~play_grain = {arg i, dur=1;
		var p = ~partials[i];
		~synths.add(Synth(\grain, [\chan, p[\channel].postln, \freq, p[\freq], \amp, 0.25, \dur, dur]));
	};

	Ndef(\coil, {
		// var in = SoundIn.ar([0,1,2,3]);
		var knobs = [\knob_0,\knob_1,\knob_2,\knob_3].collect{arg k; k.kr(0, 3e-2)};
		var fd = [\fader_0,\fader_1,\fader_2,\fader_3].collect{arg k; k.kr(0, 3e-2)};

		var cf = 2.pow(knobs *7 +7);

		var out = ~partials.do{ arg p;
			var sig = SinOsc.ar(
				SinOsc.ar(-3.0.rand.exp)*p[\freq_std]/2 + p[\freq_mean]
			// )*p[\amp].sqrt/8/((p[\freq]-cf).abs+1).log.abs()*fd[p[\channel]%4];
		)*p[\amp].sqrt/8*fd[p[\channel]%4];
			Out.ar(p[\channel], sig)
			};
	});

	// Ndef(\coil, {
	// 	// var in = SoundIn.ar([0,1,2,3]);
	// 	var knobs = [\knob_0,\knob_1,\knob_2,\knob_3].collect{arg k; k.kr(0, 3e-2)};
	// 	var fd = [\fader_0,\fader_1,\fader_2,\fader_3].collect{arg k; k.kr(0, 3e-2)};
	// 	var fr = [
	// 		[1014, 2773, 3596, 3987], //ribbed pale
	// 		[831, 1072, 1496, 2318], //dome
	// 		[1217, 3165, 4930, 5325], //small brown
	// 		[1303, 3425, 4850, 6270], //small yellow
	// 		[1095, 2827, 3055, 4812], //medium yellow stripe
	// 		[653, 1980, 2007, 3030], //medium heavy pale
	// 		[357, 1118, 1517, 1774], //large grungy
	// 		[311.5, 1036, 1490, 2078], //large mottled
	// 	];
	//
	// 	// var out = 8.collect{ arg i; Mix(SinOsc.ar(fr[i])*fd.pow(3))/4};
	//
	// 	// var out = 8.collect{ arg i; Mix(SinOsc.ar(
	// 	// fr[i]*2.pow(SinOsc.ar(i+32+[8,16,24,32]/1200)/20)
	// 	// )*fd.pow(3))/4};
	//
	// 	// var out = 8.collect{ arg i; Mix(SinOsc.ar(
	// 	// fr[i]*2.pow(SinOsc.ar(i+32+[8,16,24,32]/2000)/20)
	// 	// )*fd.pow(3)*SinOsc.ar(i +16 /5).clip(0,1))/4};
	//
	// 	// var out = 8.collect{ arg i; Mix(
	// 	// SinOsc.ar(fr[i])
	// 	// *(SinOsc.ar(i+32+[8,16,24,32]/512)-0.95).clip(0,1)
	// 	// )*fd.pow(3)/4};
	//
	// 	var out = 8.collect{ arg i; Mix(
	// 		SinOsc.ar(fr[i])
	// 		*(LFPulse.ar(i+32+[8,16,24,32]/512, width:0.02))
	// 	)*fd.pow(3)/4};
	//
	//
	// 	// out.poll;
	// 	// out = SinOsc.ar([5,6,3,4] + 0.1) +1 /2 * out;
	// 	Out.ar(0, out);
	// });

}
)

(
{
	~partials.size.do{ arg i;
		~play_grain.(i, 0.3);
		0.2.sleep;
	}
}.fork
)

(
{
	128.do{ arg i;
		// ~play_bell.(i%8+1);
		// ~play_bell.(i*3+2.rand%8+1);
		~play_bell.(8.rand+1);
		[0.5, 0.25, 0.125, 0.0625].choose.sleep;
		// 0.25.sleep;
	}
}.fork
)

Recorder(s).record("/Users/victor/Music/SuperCollider Recordings/cnn.wav", ~record_bus.index, ~record_bus.numChannels);