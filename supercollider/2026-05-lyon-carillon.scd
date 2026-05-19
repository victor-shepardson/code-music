(
s.options.sampleRate = 48000;
s.options.numInputBusChannels = 2;
s.options.numOutputBusChannels = 8;
s.options.hardwareBufferSize = 512;
s.options.blockSize = 128;
// s.options.inDevice =  "K-Mix";
s.options.outDevice = "BlackHole 16ch";
s.options.numWireBufs = 512;
s.options.memSize = 8192*256;


~csv_dir = PathName("/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/recordings-apr27/austin-recordings-edit/austin_csv");
~csv_dir2 = PathName("/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/recordings-apr27/austin-recordings-edit/subcarillon_csv");

~channels = 8;

~read_csv = {
	arg path;
	CSVFileReader.read(path).collect(_.collect(_.interpret))
	// .sort{ arg a, b; a[0] < b[0] }; // sort by frequency ascending
	.sort{ arg a, b; (a[1]*a[2]) > (b[1]*b[2]) }; // sort by power descending
};

~data = ~csv_dir.files.collect{
	arg path;
	var up_path = PathName(path.parentPath).parentPath +/+ (~csv_dir.fileName++"_negative") +/+ path.fileName;
	var down_path = PathName(path.parentPath).parentPath +/+ (~csv_dir.fileName++"_negative_down") +/+ path.fileName;
	(
		midi: path.fileNameWithoutExtension.asInteger,
		normal: ~read_csv.(path.fullPath),
		up: ~read_csv.(up_path),
		down: ~read_csv.(down_path)
	)
};

~data2 = (~csv_dir.files++~csv_dir2.files).collect{
	// ~data2 = (~csv_dir2.files).collect{
	arg path;
	(
		midi: path.fileNameWithoutExtension.asInteger,
		normal: ~read_csv.(path.fullPath),
	)
};



~transpose = 7;

~cumdelay = Dictionary();
~data2.do{ |bell,i|
	var amp = bell[\normal].flop[1];
	var tau = bell[\normal].flop[2];
	~cumdelay[bell[\midi]] = [0] ++ (tau * (amp/amp.minItem).log).integrate
}; // full

~pad_params = [\attack,10,\release,10];

s.waitForBoot{

	~bell_bus = Bus.audio(s, ~channels);

	~acoustic_chan = 0;
	~explode_chan = 1;
	~ghost_chan = 2;
	~pad_chan = 3;

	~explode_params = [\delay_scale, 0.1, \decay_scale, 1, \decay_pow, 0.25, \amp_pow, 0.25, \attack, 0.005];
	~detune_params = [\decay_scale, 2, \attack, 4];

	MIDIClient.init;
	MIDIIn.connectAll;
	// ~midi = MIDIOut.newByName("IAC Driver", "Bus 1").latency_(0);

	~ghost_start_time = SystemClock.seconds;

	// ~mpk_src = MIDIClient.sources.detect { |e| e.device.containsi("MPK") };
	// ~mpk_src.notNil.if{
	~bus_src = MIDIClient.sources.detect { |e| e.name.containsi("Bus 2") };
	~bus_src.notNil.if{
		~key_synths = Dictionary();
		MIDIdef.noteOn(\keyboard, {
			arg val, num, chan, src;
			[\on, chan, num, val].postln;
			(chan==~pad_chan).if{
				~key_synths[num].notNil.if{
					~key_synths[num].free;
					~key_synths.removeAt(num);
				};
				// ~key_synths[num] = Synth(("bell_pad_"++num).asSymbol, ~pad_params);
				~key_synths[num] = ~bell_pad.(num, ~pad_params);
			};
			(chan==~acoustic_chan).if{~play_bell.(num, (val-127 /3).dbamp)};
			(chan==~explode_chan).if{
				// ~synths.add(Synth(
				// ("bell_explode_"++num).asSymbol, ~explode_params++[
				// \gain, (127-val /3).dbamp]))
				~bell_explode.performKeyValuePairs(\value, ~explode_params++[
					\midinote, num,
					\gain, (val-127 /3 - 24).dbamp.postln]);
			};
			(chan==~ghost_chan).if{
				(SystemClock.seconds - ~ghost_start_time > 0.1).if{~release.()};
				~ghost_start_time = SystemClock.seconds;
				~synths.add(Synth(("bell_detune_"++num).asSymbol, ~detune_params++[
					\gain, (val-127/3).dbamp
			]))};
		});
		MIDIdef.noteOff(\keyboardOff, {
			arg val, num, chan, src;
			// num.postln;
			(chan==~pad_chan).if{
				~key_synths[num].notNil.if{
					~key_synths[num].release;
					~key_synths.removeAt(num);
			}};

		})
	};

	~grid_src = MIDIClient.sources.detect { |e| e.device.containsi("Grid") };
	~grid_src.notNil.if{
		MIDIdef.cc(\controller, {
			arg val, num, chan, src;
			var set = { |n,k,v| Ndef(n).set(k.postln, v.postln) };
			// [\cc, val, num, chan].postln;
			switch(num)
			//pots
			{32}{}
			{33}{}
			{34}{}
			{35}{}
			//faders
			{36}{set.(\mixer, \fader_0, val/127)}
			{37}{set.(\mixer, \fader_1, val/127)}
			{38}{set.(\mixer, \fader_2, val/127)}
			{39}{set.(\mixer, \fader_3, val/127)}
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


	Ndef(\mixer, {
		var in0 = In.ar(~bell_bus.index,~channels) * 12.dbamp; // multi
		var in1 = \in_1.ar(0!2); //stereo
		var in2 = \in_2.ar(0!2); //stereo
		var in3 = \in_3.ar(0!2); //stereo
		var fd0 = \fader_0.kr(0, 3e-2);
		var fd1 = \fader_1.kr(0, 3e-2);
		var fd2 = \fader_2.kr(0, 3e-2);
		var fd3 = \fader_3.kr(0, 3e-2);
		Limiter.ar(
			(in0*fd0.pow(2)) + ((in1*fd1.pow(2)) + (in2*fd2.pow(2)) + (in3*fd3.pow(2))++DC.ar(0!(~channels-2)))
		);
	}).play;

	~half_rates = [0.499,0.501];
	Ndef(\half, {
		var bdur = 64*SampleDur.ir;
		var ramp = bdur;
		var maxt = 10;
		var in = DelayC.ar(Limiter.ar(HPF.ar(Mix(\in.ar(0!2)), 200)), 10, 1);
		// var in = DelayC.ar(Limiter.ar(HPF.ar(SoundIn.ar([0]), 200)), 10, 1);
		//detect onsets
		var chain = FFT(LocalBuf(256), in);
		var ons = Onsets.kr(chain, 0.3, \complex);
		// delay line jumps to present on onset
		var tgl = ToggleFF.kr(ons);
		var route = [tgl, 1-tgl];
		var dt = Sweep.ar(ons*route);
		var env = Slew.ar(K2A.ar(route), 1/ramp, 1/ramp);//.lag(0.001);
		var decay = Slew.ar(K2A.ar(1-route), SampleRate.ir, 1/maxt);
		var del = ~half_rates.collect{ |r| Mix( DelayC.ar(in, maxt, dt*(1-r) + bdur)*env*decay)};
		del;//Mix(del)!2;
		// WhiteNoise.ar*1e-3!2
	});

	~double_rates = [2,4];
	Ndef(\double, {
		var bdur = 64*SampleDur.ir;
		var ramp = bdur;
		var maxt = 20;
		var in = DelayC.ar(Limiter.ar(6.dbamp*HPF.ar(LPF.ar(Mix(\in.ar(0!2)), 10000), 50)), 10, 0.5);
		// var in = DelayC.ar(Limiter.ar(6.dbamp*HPF.ar(LPF.ar(SoundIn.ar([0]), 10000), 50)), 10, 0.5);
		//detect onsets
		var chain = FFT(LocalBuf(256), in);
		var ons = Onsets.kr(chain, 0.3, \complex, mingap:100);
		// var lastons = Latch.kr(Delay1.kr(ons), ons);
		var tgl = ToggleFF.kr(ons);
		var route = [tgl, 1-tgl];
		var dts = Sweep.ar(ons*route); // time since last two onsets
		var del = ~double_rates.collect{ |r|
			var dt =  Phasor.ar(ons, SampleDur.ir*(1-r), dts[0], dts[1], dts[0]);
			var phase = Sanitize.ar(dt - dts[0] / (dts[1]-dts[0]));
			var ramp = 1 - (phase * 2 - 1).abs;
			ramp = (ramp*100).clip(0,1);
			Mix(DelayC.ar(in, maxt, dt)*ramp * (1-(dt/maxt)).clip(0,1));//.pow(0.5);
		};
		var env = Amplitude.ar(in,0.1,0.1) / (Amplitude.ar(del,0.1,0.1)+1e-2);//Slew.ar(K2A.ar(route), 1/ramp, 1/ramp);//.lag(0.001);
		del = del * env.pow(0.5);
		// del!2
		del// Mix(del)
	});

	/*~bell_detune = { arg midinote=60, decay_scale=1, gain=1, attack=0.03;
		var bell = ~data.detect{ arg b; b[\midi]==midinote}[\normal];
		var bus = ~bell_bus.index+(~synth_number%~channels);
		~synth_number = ~synth_number+1;
		bell.do{ arg partial, i;
			var freq = partial[0] * ~transpose.midiratio;
			var amp = partial[1].pow(amp_pow) * gain;
			var decay = partial[2].pow(decay_pow) * (60).dbamp.log * decay_scale;
			var phase = partial[3]?0;

			~synths.add(Synth(\partial_detune, [
				freq:freq, amp:amp, decay:decay, phase:phase, attack:attack, bus:bus]));
		};
	};
	SynthDef(\partial_detune, {
		arg freq1, freq2, amp1, amp2, decay, phase, attack, bus;
		var env = EnvGen.ar(Env.perc(attack, decay), doneAction:Done.freeSelf);
		var freq = XLine.ar(
			[freq1, freq1],
			[row[\up][i][j], row[\down][i][j]],// row[\up][i][j],
			dur:dec*decay_scale
		).lag(dec*decay_scale)
		var partial = FSinOsc.ar(freq, phase, amp) * env;
		// TODO: channel mixing
		Out.ar(bus, partial);
	}, [\ir,\ir,\ir,\ir,\ir]).add;*/

	~data.do{
		arg row;
		var midinote = row[\midi];
		SynthDef(("bell_detune_"++midinote).asSymbol.postln, {
			arg decay_scale=1, attack=0.03, gain=0.5, gate=1, bus=0;

			var allDone = 1;
			var line = { arg i, j;
				var dec = row[\normal][i][2];
				XLine.ar(
					[row[\normal][i][j], row[\normal][i+1][j]],
					[row[\up][i][j], row[\down][i][j]],// row[\up][i][j],
					dur:dec*decay_scale
				).lag(dec*decay_scale)
			};
			var sig = (row[\normal].size-3).collect{ arg i; // TODO -3 ??? csv read problem?
				var freq = line.(i, 0) * ~transpose.midiratio;
				var amp = row[\normal][i][1] ;//line.(i, 1);
				var decay = row[\normal][i][2] * (60).dbamp.log * decay_scale; // convert time constant to db60
				var phase = row[\normal][i][3];
				var attack = 5e-4;
				var env = EnvGen.ar(Env.perc(attack, decay));//.delay(delay_scale*~cumdelay[0][i]));
				var partial = Mix(SinOsc.ar(freq, phase, amp)) * env;
				allDone = allDone * Done.kr(env);
				partial
			};

			FreeSelf.kr(allDone);

			sig = Mix(sig) / 4 * gain;
			sig = (midinote%2==0).if{[0,sig]}{[sig,0]};
			// sig = Splay.ar(sig.scramble) / 2 * gain;

			sig = sig * EnvGen.ar(Env.adsr(attack,0,1,0.5), gate, doneAction:Done.freeSelf);

			Out.ar(bus, sig);
		}, [\ir,\ir,\ir]).add;
	};

	~synth_number = 0;
	~bell_explode = { arg midinote=60, delay_scale=1, decay_scale=1, decay_pow=1, amp_pow=1, gain=1, attack=0.03;
		// TODO: data2?
		var bell = ~data.detect{ arg b; b[\midi]==midinote}[\normal];
		var bus = ~bell_bus.index+(~synth_number%~channels);
		~synth_number = ~synth_number+1;
		bell.do{ arg partial, i;
			var freq = partial[0] * ~transpose.midiratio;
			var amp = partial[1].pow(amp_pow) * gain;
			var decay = partial[2].pow(decay_pow) * (60).dbamp.log * decay_scale;
			var phase = partial[3]?0;
			var delay = delay_scale*~cumdelay[midinote][i];

			// SystemClock.sched(delay, {~synths.add(
			// Synth(\partial, [freq:freq, amp:amp, decay:decay, phase:phase, attack:attack, bus:~bell_bus.index+(~synth_number%~channels)])
// );nil});
			s.makeBundle(delay, {Synth(\partial, [
				freq:freq, amp:amp, decay:decay, phase:phase, attack:attack, bus:bus])});
		};
	};
	SynthDef(\partial, {
		arg freq, amp, decay, phase, attack, bus;
		var env = EnvGen.ar(Env.perc(attack, decay), doneAction:Done.freeSelf);
		var partial = FSinOsc.ar(freq, phase, amp) * env;
		// TODO: channel mixing
		Out.ar(bus, partial);
	}, [\ir,\ir,\ir,\ir,\ir]).add;

	~data2.do{
		arg row;
		var midinote = row[\midi];
/*		SynthDef(("bell_"++midinote).asSymbol.postln, {
			arg delay_scale=1, decay_scale=1, decay_pow=1, amp_pow=1, gain=1, attack=0.00, gate=1;

			var sig = Klank.ar(`[
				row[\normal].flop[0] * ~transpose.midiratio,
				row[\normal].flop[1],
				row[\normal].flop[2].pow(decay_pow) * (60).dbamp.log * decay_scale
			], Impulse.ar(0));

			// sig = HPF.ar(sig*gain, 40);
			sig = sig*gain;
			sig = (midinote%2==0).if{[0,sig]}{[sig,0]};

			sig = sig * EnvGen.ar(Env.asr(attack,1,0.5), gate, doneAction:Done.freeSelf);

			Out.ar(~bell_bus.index, sig);
		}, [\ir,\ir,\ir,\ir,\ir,\ir]).add;*/

		/*SynthDef(("bell_explode_"++midinote).asSymbol.postln, {
			arg delay_scale=1, decay_scale=1, decay_pow=1, amp_pow=1, gain=1, attack=0.03, gate=1;

			// var allDone = 1;
			// var end = 0;
			var sig = (row[\normal].size).collect{ arg i;
				var freq = row[\normal][i][0] * ~transpose.midiratio;
				var amp = row[\normal][i][1].pow(amp_pow);
				var decay = row[\normal][i][2].pow(decay_pow) * (60).dbamp.log * decay_scale; // convert time constant to db60
				var phase = row[\normal][i][3]?0;
				var delay = delay_scale*~cumdelay[midinote][i];
				var attack = 5e-3;
				var env = EnvGen.ar(Env.perc(attack, decay).delay(delay));
				var partial = FSinOsc.ar(freq, phase, amp) * env;
				// allDone = allDone * Done.kr(env);
				// end = end.max(delay+decay);
				partial
				// pinged filter is less efficient
				// Ringz.ar(TDelay.ar(Impulse.ar(0), delay_scale*~cumdelay[midinote][i]), freq, decay)*amp;
			};

			// FreeSelf.kr(allDone);

			sig = SplayAz.ar(~channels, sig, center:midinote, spread:2);
			// sig = HPF.ar(sig / 4 * gain, 40);
			// sig = HPF.ar(Mix(sig) / 4 * gain, 40);
			// sig = (midinote%2==0).if{[0,sig]}{[sig,0]};
			// sig = HPF.ar(Splay.ar(sig.scramble) / 2 * gain, 40);

			sig = sig
			* EnvGen.ar(Env.adsr(attack,0,1,0.5), gate, doneAction:Done.freeSelf)
			// * EnvGen.ar(Env.linen(0,end,0.5), doneAction:Done.freeSelf)
			;

			DetectSilence.ar(sig, -100.dbamp, 0.5, doneAction: Done.freeSelf);

			Out.ar(~bell_bus.index, sig);
		}, [\ir,\ir,\ir,\ir,\ir,\ir]).add;*/

	// };////////DEBUG

		SynthDef(("bell_pad_"++midinote).asSymbol.postln, {
			arg attack=0.03, release=0.03, gain=1, gate=1, bus=~bell_bus.index;

			// TODO use fixed osc bank
			/*var sig = row[\normal].collect{ arg r;
				var freq = r[0] * ~transpose.midiratio;
				var amp = r[1] * r[2] * (-12).dbamp;//line.(i, 1);
				var phase = r[3]?0;
				var partial = SinOsc.ar(freq, phase, amp);
				partial
			};*/
			var sig = Klang.ar(`[
				row[\normal].flop[0] * ~transpose.midiratio,
				row[\normal].flop[1] * row[\normal].flop[2]
			]);

			// TODO: round-robin

				// sig = SplayAz.ar(~channels, sig, center:midinote, spread:0);
			// sig = Mix(sig) / 4;
			// sig = (midinote%2==0).if{[0,sig]}{[sig,0]};
			// sig = Splay.ar(sig.scramble) / 2;

			sig = sig * gain * (-12).dbamp;

			sig = sig * EnvGen.ar(Env.adsr(attack,0,1,release),gate, doneAction:Done.freeSelf);

			Out.ar(bus, sig);
		}, [\ir,\ir]).add;
	};
	~bell_pad = {arg midinote, args;
		var bus = ~bell_bus.index+(~synth_number%~channels);
		~synth_number = ~synth_number+1;
		Synth(("bell_pad_"++midinote).asSymbol, args++[\bus, bus]);
	};

	~carillon_trig = Dictionary.with(*~data.collect{
		arg row;
		row[\midi] -> Bus.control(s, 1);
	});
	~play_bell = {arg midinote, amp=1;
		var bus = ~carillon_trig[midinote];
		bus.isNil.if{("no bell "++midinote).postln}{bus.set(amp)};
	};
	Ndef(\carillon, {
		var sig = Splay.ar(~data.collect{
			arg row;
			Klank.ar(`[
				row[\normal].flop[0] * ~transpose.midiratio,
				row[\normal].flop[1],
				row[\normal].flop[2] * (60).dbamp.log
			], WhiteNoise.ar*EnvGen.ar(Env.perc(0.002, 0), InTrig.kr(~carillon_trig[row[\midi]].index))); // noise w attack
		// ], T2A.ar(InTrig.kr(~carillon_trig[row[\midi]].index.postln))); // impulse
		});
		sig
	});

	Ndef(\half).set(\in,Ndef(\carillon));
	Ndef(\double).set(\in,Ndef(\carillon));
	Ndef(\mixer).set(\in_1, Ndef(\half));
	Ndef(\mixer).set(\in_2, Ndef(\double));
	Ndef(\mixer).set(\in_3, Ndef(\carillon));
};

~synths = List[];

~release = {~synths.do(_.release); ~synths.clear};
)

(
~r1 = s.record("/Users/victor/Music/SuperCollider\ Recordings/synth.wav", bus:0, numChannels:2);
~r2 = Recorder(s).record("/Users/victor/Music/SuperCollider\ Recordings/mic.wav", bus:s.options.numOutputBusChannels, numChannels:1);
)

Ndef(\mixer).set(\fader_3, 1);
~play_bell.(56, 1);
(
{
	512.do{
		var bell = ~data.collect{arg row; row[\midi]}.choose;
		var gain = (bell==46 || (bell==48) || (bell > 49)).if{1}{(-15).dbamp};
		~play_bell.(bell, gain);
		(1.0.rand.pow(4)*0.1).sleep;
	}
}.fork
)

(
{
	16.do{
		var bell = ~data.collect{arg row; row[\midi]}.choose;
		var gain = (bell==46 || (bell==48) || (bell > 49)).if{1}{(-15).dbamp};
		~play_bell.(bell, gain);
		(1.0.rand.pow(4)).sleep;
	}
}.fork
)


Ndef(\carillon).pause

Ndef(\mixer).set(\fader_0, 1);
~synths.add(Synth(\bell_59));
(
{
	16.do{
		var bell = 82.rand+22;
		var gain = (bell==46 || (bell==48) || (bell > 49)).if{1}{(-15).dbamp};
		~synths.add(Synth(("bell_"++bell.asString).asSymbol, [
			\decay_scale, 0.5.rand+0.2, \gain, gain]));
		0.25.rand.sleep;
	}
}.fork
)

~release.();




(
~r1.stopRecording;
~r2.stopRecording;
)

// ~synths.add(Synth(\bell_detune_46, [\decay_scale, 10, \attack, 10]))


// C#5 73
// D% 74
~detune_params_hi = [\decay_scale, 16, \attack, 6];
~synths.add(Synth(\bell_detune_73, ~detune_params_hi)); //C#
~synths.add(Synth(\bell_detune_74, ~detune_params_hi)); //D
~synths.add(Synth(\bell_detune_78, ~detune_params_hi)); //F#
~synths.add(Synth(\bell_detune_81, ~detune_params_hi)); //A


~synths.add(Synth(\bell_explode_56, ~explode_params));


(
~release.();
~explode_params = [\delay_scale, 0.1, \decay_scale, 1, \decay_pow, 0.25, \amp_pow, 0.25, \attack, 5, \gain, -15.dbamp];
~dur = 0.5;
Routine{
	// C#5 73
	~synths.add(Synth(\bell_explode_73, ~explode_params));
	~dur.sleep;
	// F#5 79
	~synths.add(Synth(\bell_explode_78, ~explode_params));
	~dur.sleep;
	// D5 75
	~synths.add(Synth(\bell_explode_74, ~explode_params));
	~dur.sleep;
	// A5 82
	~synths.add(Synth(\bell_explode_81, ~explode_params));
	(~dur*2).sleep;
	// F#5 79
	// ~synths.add(Synth(\bell_explode_79, [\delay_scale, ~ds, \decay_scale, 5, \attack, 0.05]))
	// C#6 85
	~synths.add(Synth(\bell_explode_85, ~explode_params));
	(~dur*2).sleep;
	// A5 82
	// ~synths.add(Synth(\bell_explode_82, [\delay_scale, ~ds, \decay_scale, 5, \attack, 0.05]))
	// D6
	~synths.add(Synth(\bell_explode_86, ~explode_params));
	(~dur*4).sleep;

	// C#6 85
	// ~synths.add(Synth(\bell_explode_85, [\delay_scale, ~ds, \decay_scale, 5, \attack, 0.05]))
	// F#6 91
	// ~synths.add(Synth(\bell_explode_91, [\delay_scale, ~ds, \decay_scale, 5, \attack, 0.05]))
	// D6 87
	// ~synths.add(Synth(\bell_explode_87, [\delay_scale, ~ds, \decay_scale, 5, \attack, 0.05]))
	// A6 94
	~synths.add(Synth(\bell_explode_94, ~explode_params));
	(~dur).sleep;
	// F#6 91
	~synths.add(Synth(\bell_explode_90,  ~explode_params));
	(~dur).sleep;
	// C#7 97
	~synths.add(Synth(\bell_explode_97, ~explode_params));
}.play;
)



// 1: B3 C#4 D4
(
~detune_params = [\decay_scale, 8, \attack, 8];
~synths.add(Synth(\bell_detune_59, ~detune_params)); //B3
~synths.add(Synth(\bell_detune_61, ~detune_params)); //C#
~synths.add(Synth(\bell_detune_62, ~detune_params)); //D
)

// 2: G#3 A#3 C#4
(
~release.();
~synths.add(Synth(\bell_detune_56, ~detune_params)); //G#3
~synths.add(Synth(\bell_detune_58, ~detune_params)); //A#3
~synths.add(Synth(\bell_detune_61, ~detune_params)); //C#4
)

// 3: A3 C#4 F#4
(
~release.();
~synths.add(Synth(\bell_detune_57, ~detune_params)); //A3
~synths.add(Synth(\bell_detune_61, ~detune_params)); //C#3
~synths.add(Synth(\bell_detune_66, ~detune_params)); //F#4
)

// 4: G3 C#4 E4
(
~release.();
~synths.add(Synth(\bell_detune_55, ~detune_params)); //G3
~synths.add(Synth(\bell_detune_61, ~detune_params)); //C#4
~synths.add(Synth(\bell_detune_64, ~detune_params)); //E4
)

// 5: G#3 B4 C#4
(
~release.();
~synths.add(Synth(\bell_detune_56, ~detune_params)); //G#3
~synths.add(Synth(\bell_detune_59, ~detune_params)); //C#3
~synths.add(Synth(\bell_detune_61, ~detune_params)); //C#4
)

// 6: E3 F#3 C#4
(
~release.();
~synths.add(Synth(\bell_detune_52, ~detune_params)); //E3
~synths.add(Synth(\bell_detune_54, ~detune_params)); //F#3
~synths.add(Synth(\bell_detune_61, ~detune_params)); //C#4
)

// 7: F#3 D3 B3
(
~release.();
~synths.add(Synth(\bell_detune_54, ~detune_params)); //F#3
~synths.add(Synth(\bell_detune_50, ~detune_params)); //D3
~synths.add(Synth(\bell_detune_59, ~detune_params)); //B3
)



~synths.add(Synth(\bell_explode_46, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, 6.dbamp]));


~synths.add(Synth(\bell_detune_46, [\decay_scale, 10, \gain, 3.dbamp]))


~synths.add(Synth(\bell_explode_46, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, 8.dbamp]));
~synths.add(Synth(\bell_explode_45, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, (-5).dbamp]));
~synths.add(Synth(\bell_explode_40, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, (-6).dbamp]));
~synths.add(Synth(\bell_explode_39, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, (-7).dbamp]));
~synths.add(Synth(\bell_explode_34, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, (-12).dbamp]));
~synths.add(Synth(\bell_explode_33, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, (-13).dbamp]));
~synths.add(Synth(\bell_explode_28, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, (-15).dbamp]));
~synths.add(Synth(\bell_explode_27, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, (-16).dbamp]));
~synths.add(Synth(\bell_explode_22, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, (-18).dbamp]));
~synths.add(Synth(\bell_explode_21, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, (-20).dbamp]));
~synths.add(Synth(\bell_explode_16, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, (-21).dbamp]));
~synths.add(Synth(\bell_explode_15, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, (-22).dbamp]));
~synths.add(Synth(\bell_explode_10, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, (-23).dbamp]));

~synths.add(Synth(\bell_explode_16, [\delay_scale, 0.32, \decay_scale, 1, \attack, 0.01, \amp_pow, 0.25, \gain, (-20).dbamp]));
~synths.add(Synth(\bell_explode_22, [\delay_scale, 0.24, \decay_scale, 1, \attack, 0.01, \amp_pow, 0.25, \gain, (-19).dbamp]));
~synths.add(Synth(\bell_explode_28, [\delay_scale, 0.16, \decay_scale, 1, \attack, 0.01, \amp_pow, 0.25, \gain, (-18).dbamp]));
~synths.add(Synth(\bell_explode_34, [\delay_scale, 0.08, \decay_scale, 1, \attack, 0.01, \amp_pow, 0.25, \gain, (-17).dbamp]));
~synths.add(Synth(\bell_explode_40, [\delay_scale, 0.04, \decay_scale, 1, \attack, 0.01, \amp_pow, 0.25, \gain, (-16).dbamp]));
~synths.add(Synth(\bell_explode_46, [\delay_scale, 0.02, \decay_scale, 1, \attack, 0.01, \amp_pow, 0.25, \gain, (-15).dbamp]));

~synths.add(Synth(\bell_explode_46, [\delay_scale, 0.01, \decay_scale, 1, \attack, 0.01, \amp_pow, 0.25, \gain, (-15).dbamp]));

~synths.add(Synth(\bell_explode_46, [\delay_scale, 0.005, \decay_scale, 1, \attack, 0.01, \amp_pow, 0.3, \gain, (-12).dbamp]));

~synths.add(Synth(\bell_explode_46, [\delay_scale, 0.002, \decay_scale, 1, \attack, 0.01, \amp_pow, 0.4, \gain, (-10).dbamp]));

~synths.add(Synth(\bell_explode_46, [\delay_scale, 0.001, \decay_scale, 1, \attack, 0.01, \amp_pow, 0.5, \gain, (-5).dbamp]));

~synths.add(Synth(\bell_explode_46, [\delay_scale, 0.0005, \decay_scale, 1, \attack, 0.01, \amp_pow, 0.75, \gain, (2).dbamp]));

~synths.add(Synth(\bell_explode_46, [\delay_scale, 0, \decay_scale, 1, \attack, 0.01, \gain, 10.dbamp]));


//random
(
{
	16.do{
		var bell = 82.rand+22;
		var gain = (bell==46 || (bell==48) || (bell > 49)).if{1}{(-15).dbamp};
		~synths.add(Synth(("bell_explode_"++bell.asString).asSymbol, [
			\delay_scale, (-2.0.rand-8).exp, \decay_scale, 0.5.rand+0.2, \attack, 0.01, \gain, gain]));
		0.25.rand.sleep;
	}
}.fork
)


//up
(
{
~release.();
	82.do{ |i|
		var bell = i+22;
		var line = i/81;
		var gain = (bell==46 || (bell==48) || (bell > 49)).if{1}{(-15).dbamp};
		~synths.add(Synth(("bell_explode_"++bell.asString).asSymbol, [
			\delay_scale, 0, \decay_scale, 0.9*line.pow(4)+0.1, \attack, 0.005, \gain, gain]));
		0.125.sleep;
	}
}.fork
)

//down
(
{
~release.();
	56.do{ |i|
		var bell = 81+22-i;
		var line = i/55;
		var gain = (bell==46 || (bell==48) || (bell > 49)).if{1}{(-15).dbamp};
		~synths.add(Synth(("bell_explode_"++bell.asString).asSymbol, [
			\delay_scale, 0, \decay_scale, 0.8*line.pow(4)+0.1, \attack, 0.005, \gain, gain]));
		(line/8 + 0.125.rand).sleep;
	}
}.fork
)

// tritones
(
{
~release.();
	(71*4).do{ |i|
		var bell = (i*6 + 5)%71+22;
		var line = i/(71*4);
		var gain = (bell==46 || (bell==48) || (bell > 49)).if{1}{(-15).dbamp};
		~synths.add(Synth(("bell_explode_"++bell.asString).asSymbol, [
			\delay_scale, 0.00, \decay_scale, 0.45*line.pow(6)+0.05, \attack, 0.005, \gain, gain]));
		(0.0625*2.pow(line)).sleep;
	}
}.fork
)


/*~explode_params_lo = [\delay_scale, 0.05, \decay_scale, 0.5, \decay_pow, 0.25, \amp_pow, 0.25, \attack, 5, \gain, -15.dbamp];

~synths.add(Synth(\bell_explode_46, ~explode_params_lo));
~synths.add(Synth(\bell_explode_34, ~explode_params_lo));
~synths.add(Synth(\bell_explode_22, ~explode_params_lo));
~synths.add(Synth(\bell_explode_10, ~explode_params_lo));*/


/*

~synths.add(Synth(\bell_pad_46, ~pad_params))

~synths.add(Synth(\bell_pad_61, ~pad_params))

~synths.add(Synth(\bell_pad_50, ~pad_params))*/


~synths.do(_.free)

~synths.do{arg item; item.notNil.if{item.free}}

Ndef(\mixer).set(\fader_0, 1);
