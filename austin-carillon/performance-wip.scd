(
s.options.sampleRate = 48000;
s.options.numInputBusChannels = 2;
s.options.numOutputBusChannels = 2;
s.options.hardwareBufferSize = 64;
s.options.blockSize = 64;
// s.options.inDevice =  "K-Mix";
// s.options.outDevice = "K-Mix";
s.options.numWireBufs = 512;
s.options.memSize = 8192*256;

// ~tables = ~tables.collect(_.sort{ arg a, b; a[0] < b[0] }); // sort by frequency ascending

~bell_to_midi = {arg bell; (bell>55).if{160-(2*bell)}{105-bell}};

~csv_dir = PathName("/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/recordings-apr27/austin-recordings-edit/wip_austin_csv");

~read_csv = {
	arg path;
	CSVFileReader.read(path).collect(_.collect(_.interpret))
	.sort{ arg a, b; a[0] < b[0] }; // sort by frequency ascending
};

~data = ~csv_dir.files.collect{
	arg path;
	var up_path = PathName(path.parentPath).parentPath +/+ (~csv_dir.fileName++"_negative") +/+ path.fileName;
	var down_path = PathName(path.parentPath).parentPath +/+ (~csv_dir.fileName++"_negative_down") +/+ path.fileName;
	(
		midi: ~bell_to_midi.(path.fileNameWithoutExtension.asInteger),
		normal: ~read_csv.(path.fullPath),
		up: ~read_csv.(up_path),
		down: ~read_csv.(down_path)
	)
};

~transpose = 0;

~cumdelay = Dictionary();
~data.do{ |bell,i|
	var amp = bell[\normal].flop[1];
	var tau = bell[\normal].flop[2];
	~cumdelay[bell[\midi]] = [0] ++ (tau * (amp/amp.minItem).log).integrate
}; // full

~pad_params = [\attack,10,\release,10];

s.waitForBoot{

	/*~tables = [
		CSVFileReader.read("/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/recordings-apr27/austin-recordings-edit/austin_csv/"++~bell++".csv").collect(_.collect(_.interpret)),
		CSVFileReader.read("/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/recordings-apr27/austin-recordings-edit/austin_csv_negative/"++~bell++".csv").collect(_.collect(_.interpret)),
		CSVFileReader.read("/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/recordings-apr27/austin-recordings-edit/austin_csv_negative_down/"++~bell++".csv").collect(_.collect(_.interpret))
	];*/

	//freq, amp, tau, phi


	~bell_bus = Bus.audio(s, 1);

	MIDIClient.init;
	MIDIIn.connectAll;
	~midi = MIDIOut.newByName("IAC Driver", "Bus 1").latency_(0);

	~mpk_src = MIDIClient.sources.detect { |e| e.device.containsi("MPK") };
	~mpk_src.notNil.if{
		var on =
		~key_synths = Dictionary();
		MIDIdef.noteOn(\keyboard, {
			arg val, num, chan, src;
			num.postln;
			~key_synths[num].notNil.if{
				~key_synths[num].free;
				~key_synths.removeAt(num);
			};
			~key_synths[num] = Synth(("bell_pad_"++num).asSymbol, ~pad_params);
		});
		MIDIdef.noteOff(\keyboardOff, {
			arg val, num, chan, src;
			num.postln;
			~key_synths[num].notNil.if{
				~key_synths[num].release;
				~key_synths.removeAt(num);
			}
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
		var in0 = In.ar(~bell_bus.index,1) * 12.dbamp;//\in_0.ar(0);
		var in1 = \in_1.ar(0);
		var in2 = \in_2.ar(0);
		var in3 = \in_3.ar(0);
		var fd0 = \fader_0.kr(0, 3e-2);
		var fd1 = \fader_1.kr(0, 3e-2);
		var fd2 = \fader_2.kr(0, 3e-2);
		var fd3 = \fader_3.kr(0, 3e-2);
		Limiter.ar(
			(in0*fd0.pow(2)) + (in1*fd1.pow(2)) + (in2*fd2.pow(2)) + (in3*fd3.pow(2))
		)!2;
	}).play;


	~data.do{
		arg row;
		var midinote = row[\midi];
		SynthDef(("bell_detune_"++midinote).asSymbol.postln, {
			arg decay_scale=1, attack=0.03, gain=0.5, gate=1;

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

			sig = sig * EnvGen.ar(Env.adsr(attack,0,1,0.5), gate);

			Out.ar(~bell_bus.index, sig);
		}, [\ir,\ir]).add;

		SynthDef(("bell_delay_"++midinote).asSymbol.postln, {
			arg delay_scale=1, decay_scale=1, decay_pow=1, attack=0.03, gate=1;
			// #TODO decay pow

			var allDone = 1;
			var sig = (row[\normal].size).collect{ arg i;
				var freq = row[\normal][i][0] * ~transpose.midiratio;
				var amp = row[\normal][i][1] ;//line.(i, 1);
				var decay = row[\normal][i][2] * (60).dbamp.log * decay_scale; // convert time constant to db60
				var phase = row[\normal][i][3];
				var attack = 5e-4;
				var env = EnvGen.ar(Env.perc(attack, decay).delay(delay_scale*~cumdelay[midinote][i]));
				var partial = Mix(SinOsc.ar(freq, phase, amp)) * env;
				allDone = allDone * Done.kr(env);
				partial
			};

			FreeSelf.kr(allDone);

			sig = Mix(sig) / 4;

			sig = sig * EnvGen.ar(Env.adsr(attack,0,1,0.5), gate);

			Out.ar(~bell_bus.index, sig);
		}, [\ir,\ir]).add;

		SynthDef(("bell_pad_"++midinote).asSymbol.postln, {
			arg attack=0.03, release=0.03, gate=1;

			// TODO use fixed osc bank
			var sig = row[\normal].collect{ arg r;
				var freq = r[0] * ~transpose.midiratio;
				var amp = r[1] * r[2] * (-12).dbamp;//line.(i, 1);
				var phase = r[3];
				var partial = SinOsc.ar(freq, phase, amp);
				partial
			};

			sig = Mix(sig) / 4;

			sig = sig * EnvGen.ar(Env.adsr(attack,0,1,release),gate, doneAction:Done.freeSelf);

			Out.ar(~bell_bus.index, sig);
		}, [\ir,\ir]).add;
	};
};

~synths = List[];
)


~synths.add(Synth(\bell_detune_46, [\decay_scale, 10, \attack, 10]))



// C#5 73
// D% 74
(
~synths.add(Synth(\bell_detune_73, [\decay_scale, 5, \attack, 5])); //C#
~synths.add(Synth(\bell_detune_74, [\decay_scale, 5, \attack, 5])); //D
)

//B3 C#4 D4
(
~synths.do(_.release);
~synths.add(Synth(\bell_detune_59, [\decay_scale, 5, \attack, 5])); //B3
~synths.add(Synth(\bell_detune_61, [\decay_scale, 5, \attack, 5])); //C#
~synths.add(Synth(\bell_detune_62, [\decay_scale, 5, \attack, 5])); //D
)

// G#3 A#3 C#4
(
~synths.do(_.release);
~synths.add(Synth(\bell_detune_56, [\decay_scale, 5, \attack, 5])); //G#3
~synths.add(Synth(\bell_detune_58, [\decay_scale, 5, \attack, 5])); //A#3
~synths.add(Synth(\bell_detune_61, [\decay_scale, 5, \attack, 5])); //C#4
)

// A3 C#4 F#4
(
~synths.do(_.release);
~synths.add(Synth(\bell_detune_57, [\decay_scale, 5, \attack, 5])); //A3
~synths.add(Synth(\bell_detune_61, [\decay_scale, 5, \attack, 5])); //C#3
~synths.add(Synth(\bell_detune_67, [\decay_scale, 5, \attack, 5])); //F#4
)

// G3 C#4 E4
(
~synths.do(_.release);
~synths.add(Synth(\bell_detune_55, [\decay_scale, 5, \attack, 5])); //G3
~synths.add(Synth(\bell_detune_61, [\decay_scale, 5, \attack, 5])); //C#4
~synths.add(Synth(\bell_detune_64, [\decay_scale, 5, \attack, 5])); //E4
)

// G#3 B4 C#4
(
~synths.do(_.release);
~synths.add(Synth(\bell_detune_56, [\decay_scale, 5, \attack, 5])); //G#3
~synths.add(Synth(\bell_detune_59, [\decay_scale, 5, \attack, 5])); //C#3
~synths.add(Synth(\bell_detune_61, [\decay_scale, 5, \attack, 5])); //C#4
)

// E3 F#3 C#4
(
~synths.do(_.release);
~synths.add(Synth(\bell_detune_52, [\decay_scale, 5, \attack, 5])); //E3
~synths.add(Synth(\bell_detune_54, [\decay_scale, 5, \attack, 5])); //F#3
~synths.add(Synth(\bell_detune_61, [\decay_scale, 5, \attack, 5])); //C#4
)

// F#3 D3 B3
(
~synths.do(_.release);
~synths.add(Synth(\bell_detune_54, [\decay_scale, 1, \attack, 3])); //F#3
~synths.add(Synth(\bell_detune_50, [\decay_scale, 1, \attack, 3])); //D3
~synths.add(Synth(\bell_detune_59, [\decay_scale, 1, \attack, 3])); //B3
)


// C#5 73
~ds = 0.1;
~synths.add(Synth(\bell_delay_73, [\delay_scale, ~ds, \decay_scale, 5, \attack, 5]))
// F#5 79
~synths.add(Synth(\bell_delay_79, [\delay_scale, ~ds, \decay_scale, 5, \attack, 5]))
// D5 75
~synths.add(Synth(\bell_delay_75, [\delay_scale, ~ds, \decay_scale, 5, \attack, 5]))
// A5 82
~synths.add(Synth(\bell_delay_82, [\delay_scale, ~ds, \decay_scale, 5, \attack, 5]))
// F#5 79
// ~synths.add(Synth(\bell_delay_79, [\delay_scale, ~ds, \decay_scale, 5, \attack, 0.05]))
// C#6 85
~synths.add(Synth(\bell_delay_85, [\delay_scale, ~ds, \decay_scale, 5, \attack, 5]))
// A5 82
// ~synths.add(Synth(\bell_delay_82, [\delay_scale, ~ds, \decay_scale, 5, \attack, 0.05]))
// D6
~synths.add(Synth(\bell_delay_87, [\delay_scale, ~ds, \decay_scale, 5, \attack, 5]))
// C#6 85
// ~synths.add(Synth(\bell_delay_85, [\delay_scale, ~ds, \decay_scale, 5, \attack, 0.05]))
// F#6 91
// ~synths.add(Synth(\bell_delay_91, [\delay_scale, ~ds, \decay_scale, 5, \attack, 0.05]))
// D6 87
// ~synths.add(Synth(\bell_delay_87, [\delay_scale, ~ds, \decay_scale, 5, \attack, 0.05]))
// A6 94
~synths.add(Synth(\bell_delay_94, [\delay_scale, ~ds, \decay_scale, 5, \attack, 5]))
// F#6 91
// ~synths.add(Synth(\bell_delay_91, [\delay_scale, ~ds, \decay_scale, 5, \attack, 0.05]))
// C#7 97
~synths.add(Synth(\bell_delay_97, [\delay_scale, ~ds, \decay_scale, 5, \attack, 5]))



~synths.add(Synth(\bell_pad_46, ~pad_params))

~synths.add(Synth(\bell_pad_61, ~pad_params))

~synths.add(Synth(\bell_pad_50, ~pad_params))


~synths.do(_.release)

~synths.do{arg item; item.notNil.if{item.free}}

(
var rates = [0.499,0.501];
Ndef(\half, {
	var bdur = 64*SampleDur.ir;
	var ramp = bdur;
	var maxt = 10;
	var in = DelayC.ar(Limiter.ar(HPF.ar(SoundIn.ar([0]), 200)), 10, 1);
	//detect onsets
	var chain = FFT(LocalBuf(256), in);
    var ons = Onsets.kr(chain, 0.3, \complex);
	// delay line jumps to present on onset
	var tgl = ToggleFF.kr(ons);
	var route = [tgl, 1-tgl];
	var dt = Sweep.ar(ons*route);
	var env = Slew.ar(K2A.ar(route), 1/ramp, 1/ramp);//.lag(0.001);
	var decay = Slew.ar(K2A.ar(1-route), SampleRate.ir, 1/maxt);
	var del = Mix(rates.collect{ |r| DelayC.ar(in, maxt, dt*(1-r) + bdur)})*env*decay;
	Mix(del);
	// WhiteNoise.ar*1e-3!2
});
)

(
var rates = [2,4];
// var rates = [2,1.997,1.003];
// var rates = [1/2,1/4];
// var rates = [2,1.5];
// var rates = [2,4,8];
Ndef(\double, {
	var bdur = 64*SampleDur.ir;
	var ramp = bdur;
	var maxt = 20;
	var in = DelayC.ar(Limiter.ar(6.dbamp*HPF.ar(LPF.ar(SoundIn.ar([0]), 10000), 50)), 10, 0.5);
	//detect onsets
	var chain = FFT(LocalBuf(256), in);
    var ons = Onsets.kr(chain, 0.3, \complex, mingap:100);
	// var lastons = Latch.kr(Delay1.kr(ons), ons);
	var tgl = ToggleFF.kr(ons);
	var route = [tgl, 1-tgl];
	var dts = Sweep.ar(ons*route); // time since last two onsets
	var del = Mix(rates.collect{ |r|
		var dt =  Phasor.ar(ons, SampleDur.ir*(1-r), dts[0], dts[1], dts[0]);
		var phase = Sanitize.ar(dt - dts[0] / (dts[1]-dts[0]));
		var ramp = 1 - (phase * 2 - 1).abs;
		ramp = (ramp*100).clip(0,1);
		DelayC.ar(in, maxt, dt)*ramp * (1-(dt/maxt)).clip(0,1);//.pow(0.5);
	});
	var env = Amplitude.ar(in,0.1,0.1) / (Amplitude.ar(del,0.1,0.1)+1e-2);//Slew.ar(K2A.ar(route), 1/ramp, 1/ramp);//.lag(0.001);
	del = del ;//* env.pow(0.5);
	// del!2
	Mix(del)
});
)


Ndef(\mixer).set(\in_1, Ndef(\half));
Ndef(\mixer).set(\in_2, Ndef(\double));
