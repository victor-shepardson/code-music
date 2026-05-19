(
s.options.numWireBufs = 512;
s.options.memSize = 8192*256;

~bell = 56;

m = SimpleMIDIFile.read("/Users/victor/Dropbox/hallgrimskirkja-soundwalk-workshop/bell-body-organ/iceland-quarters.mid");
// m = SimpleMIDIFile.read("/Users/victor/Library/CloudStorage/OneDrive-Menntaský/lab-notebook/notochord/frikirkjan-2025/prompts/frikirkjan-notochord.mid");

~tables = [
	CSVFileReader.read("/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/recordings-apr27/austin-recordings-edit/austin_csv/"++~bell++".csv").collect(_.collect(_.interpret)),
	CSVFileReader.read("/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/recordings-apr27/austin-recordings-edit/austin_csv_negative/"++~bell++".csv").collect(_.collect(_.interpret)),
	CSVFileReader.read("/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/recordings-apr27/austin-recordings-edit/austin_csv_negative_down/"++~bell++".csv").collect(_.collect(_.interpret))
];

// ~table = ~table.sort{ arg a, b; a[2] > b[2] }; // sort by longest decay
// ~table = ~table.sort{ arg a, b; a[2] < b[2] }; // sort by shortest decay

// ~table = ~table.sort{ arg a, b; a[0] > b[0] }; // sort by frequency descending
~tables = ~tables.collect(_.sort{ arg a, b; a[0] < b[0] }); // sort by frequency ascending

// ~table = ~table.sort{ arg a, b; a[1] > b[1] }; // sort by amplitude descending
// ~table = ~table.sort{ arg a, b; a[1] < b[1] }; // sort by amplitude ascending

// by power (amp * tau)
// ~table = ~table.sort{ arg a, b; a[1]*a[2] > (b[1]*b[2]) }; // sort by most power
// ~tables = ~tables.collect(_.sort{ arg a, b; a[1]*a[2] < (b[1]*b[2]) }); // sort by least power

// by time to decay to half least amplitude (tau * log(amp ratio))
~minamp = ~tables.collect{ |t| t.flop[1].minItem};
// ~table = ~table.sort{ arg a, b; a[2]*(a[1]/~minamp).log > (b[2]*(b[1]/~minamp).log) }; // long decay to floor
// ~table = ~table.sort{ arg a, b; a[2]*(2*a[1]/~minamp).log < (b[2]*(2*b[1]/~minamp).log) }; // short decay to floor

~freq = ~tables.collect{ |t| t.flop[0]};
~amp = ~tables.collect{ |t| t.flop[1]};
~tau = ~tables.collect{ |t| t.flop[2]};
~phase = ~tables.collect{ |t| t.flop[3]};

~transpose = 0;

// estimate which partials belong to the minor third more than the fundamental
~is_third = { arg row;
	var f0 = ~tables[0].flop[0].minItem;
	var intv = row[0] / f0;
	var intv3 = row[0] / (f0 * 6/5);
	var intv_dist = (intv / intv.round).log2.abs;
	var intv3_dist = (intv3 / intv3.round).log2.abs;
	intv_dist > (1/24 + intv3_dist)
};

// even spacing
// ~cumdelay = (0..~tau.size-1);

// decay by 60db before next note
// ~cumdelay = [0] ++ ~tau.integrate * (60).dbamp.log;

// decay to floor (half min amplitude) before next note
~cumdelay = ~tables.collect{ |t,i| [0] ++ (~tau[i] * (~amp[i]/~minamp[i]).log).integrate}; // full
// ~cumdelay = [0] ++ (~tau * (2*~amp/~minamp).log).integrate.postln; // half

// for descending amplitude only:
// delay is time for the previous partial to decay to level of next one
// ~cumdelay = [0] ++ (1..~amp.size-1).collect{ |i| (~amp[i-1]/~amp[i]).log * ~tau[i-1]}.integrate;

~tables.shape[1];


s.waitForBoot{


	SynthDef(\bell_detune, { arg delay_scale=0, decay_scale=1, midinote=0;

		var allDone = 1;
		var line = { arg i, j;
			var dec = ~tables[0][i][2];
			XLine.ar(
				~tables[0][i][j], ~tables[1][i][j],
				dur:dec*decay_scale
			).lag(dec*decay_scale)
		};
		var sig = (~tables.shape[1]-1).collect{ arg i;
			var transpose = (midinote -55 +12 - ~bell * (midinote>0)).midiratio;
			var freq = line.(i, 0) * transpose * ~transpose.midiratio;
			var amp =  line.(i, 1);
			var decay = ~tables[0][i][2] * (60).dbamp.log * decay_scale; // convert time constant to db60
			var phase = ~tables[0][i][3];
			var attack = 5e-4;
			var env = EnvGen.ar(Env.perc(attack, decay).delay(delay_scale*~cumdelay[0][i]));
			var partial = SinOsc.ar(freq, phase, amp) * env;
			allDone = allDone * Done.kr(env);
			partial
		};

		FreeSelf.kr(allDone);

		sig = Mix(sig) / 4;

		Out.ar(0, sig!2);
	}, [\ir,\ir,\ir,\ir,\ir]).add;

	SynthDef(\bell_detune_down, { arg delay_scale=0, decay_scale=1, midinote=0;

		var allDone = 1;
		var line = { arg i, j;
			var dec = ~tables[0][i][2];
			XLine.ar(
				~tables[0][i+1][j], ~tables[2][i][j],
				dur:dec*decay_scale
			).lag(dec*decay_scale)
		};
		var sig = (~tables.shape[1]-1).collect{ arg i;
			var transpose = (midinote -55 +12 - ~bell * (midinote>0)).midiratio;
			var freq = line.(i, 0) * transpose * ~transpose.midiratio;
			var amp =  line.(i, 1);
			var decay = ~tables[0][i][2] * (60).dbamp.log * decay_scale; // convert time constant to db60
			var phase = ~tables[0][i][3];
			var attack = 5e-4;
			var env = EnvGen.ar(Env.perc(attack, decay).delay(delay_scale*~cumdelay[0][i]));
			var partial = SinOsc.ar(freq, phase, amp) * env;
			allDone = allDone * Done.kr(env);
			partial
		};

		FreeSelf.kr(allDone);

		sig = Mix(sig) / 4;

		Out.ar(0, sig!2);
	}, [\ir,\ir,\ir,\ir,\ir]).add;


	SynthDef(\bell_haas, { arg delay_scale=0, decay_scale=1, flip_stereo=0, spread=1, midinote=0;
		var bend_by = \bend_to.ir(6/5)/(6/5);
		// var bend = 2 ** (SinOsc.ar(9, mul:0.5, add:0.5) *1.1 - 0.05 * bend_by.log2;);
		// var bend = XLine.ar(1, bend_by, 5);
		var bend = bend_by.postln;

		var allDone = 1;
		var l_i=0;
		var r_i=0;
		var sig = ~tables[0].collect{ arg item, i;
			// var pan = ~is_third.(item).if{r_i=r_i+1; 0.5/(r_i-1/4+1)+0.5}{l_i=l_i+1; 0.5 - (0.5/(l_i-1/4+1))}; // separate third
			// var pan = i.mod(2); //ping pong
			// var pan = i.mod(2) -0.5 /(~table.size-i-1 /4 +1) +0.5; //center -> ping pong
			var pan = i.mod(2) -0.5 /(i/8+1) +0.5; //ping pong -> center
			// var pan = spread * (i/(~table.size-1) -0.5) +0.5; //left -> right
			var atten = [pan, 1-pan];
			var transpose = (midinote -55 +12 - ~bell * (midinote>0)).midiratio;
			var freq = ~is_third.(item).if{bend}{1.0} * item[0] * transpose * ~transpose.midiratio;
			var amp = item[1];
			// var amp = item[1] * (1- ~is_third.(item).asInteger); // neutralize third
			// var amp = item[1] * (~is_third.(item).asInteger); // only third
			var decay = item[2] * (60).dbamp.log * decay_scale; // convert time constant to db60
			var phase = item[3];
			var haas_delay = atten*7e-4;
			var attack = 5e-3*atten + 5e-4;
			var env = EnvGen.ar(Env.perc(attack, decay).delay(haas_delay + (delay_scale*~cumdelay[0][i])));
			var partial = SinOsc.ar(freq, (atten*1pi).mod(2pi)+phase, amp) * 2.pow(0-atten) * env;
			allDone = allDone * Done.kr(env);
			partial
		};

		FreeSelf.kr(allDone);

		sig = Mix(sig) / 4;

		// sig = sig.reverse * flip_stereo + (1-flip_stereo * sig);

		// sig = Limiter.ar(sig);

		Out.ar(0, sig);
	}, [\ir,\ir,\ir,\ir,\ir]).add;

	SynthDef(\bell_haas_nobend, { arg delay_scale=0.5, decay_scale=0.5, spread=1, midinote=0;
		var allDone = 1;
		var sig = ~tables[0].collect{ arg item, i;
			// var pan = ~is_third.(item).asInteger; // separate third
			// var pan = i.mod(2); //ping pong
			// var pan = i.mod(2) -0.5 /(~table.size-i-1 /4 +1) +0.5; //center -> ping pong
			var pan = i.mod(2) -0.5 /(i/8+1) +0.5; //ping pong -> center
			// var pan = spread * (i/(~table.size-1) -0.5) +0.5; //left -> right
			var atten = [pan, 1-pan];
			var transpose = (midinote - 43 - ~bell * (midinote>0)).midiratio;
			var freq = item[0] * transpose * ~transpose.midiratio;
			var amp = item[1];
			var decay = item[2] * (60).dbamp.log * decay_scale; // convert time constant to db60
			var phase = item[3];
			var haas_delay = atten*7e-4;
			var attack = 4e-3*(atten.min(0.5)-0.25);
			var env = EnvGen.ar(Env.perc(attack, decay).delay(haas_delay + (delay_scale*~cumdelay[0][i])));
			var partial = FSinOsc.ar(freq, (atten*1pi).mod(2pi)+phase, amp) * 2.pow(0-atten) * env;
			allDone = allDone * Done.kr(env);
			partial
		};///~table.flop[1].sum;

		FreeSelf.kr(allDone);

		sig = Mix(sig) / 4;

		// sig = sig.reverse * flip_stereo + (1-flip_stereo * sig);

		// sig = Limiter.ar(sig);

		Out.ar(0, sig);
	}, [\ir,\ir,\ir,\ir]).add;


	~notes = [65,67,69,70];
	~buses = (65:Bus.control, 67:Bus.control, 69:Bus.control, 70:Bus.control);

	~notes.do{ arg note;
		var bus = ~buses[note];
		var bell = note - 43;
		var table = CSVFileReader.read(
			"/Users/victor/Dropbox/austin-carillon/csv_negative_down/"
			++bell++".csv").collect(_.collect(_.interpret));

		// by time to decay to half least amplitude (tau * log(amp ratio))
		var minamp = table.flop[1].minItem;
		var cumdelay;


		table = table.sort{ arg a, b; a[1]*a[2] > (b[1]*b[2]) }; // sort by most power
		// table = table.sort{ arg a, b; a[1]*a[2] < (b[1]*b[2]) }; // sort by least power
		// table = table.sort{ arg a, b; a[0] < b[0] }; // frequency ascending
		// table = table.sort{ arg a, b; a[2]*(2*a[1]/minamp).log < (b[2]*(2*b[1]/minamp).log) }; // short decay to floor
		cumdelay = [0] ++ (table.flop[2] * (2*table.flop[1]/minamp).log).integrate.postln;


		Ndef((\bell_actuated_++note).asSymbol, {
			// var in=\in.ar(0);
			var in = InTrig.kr(bus);
			// var in = Impulsar.ar(InTrig.kr(bus));
			// var actuation = Trig.ar(in,5e-4)*WhiteNoise.ar;
			// var in = Impulse.ar(2);
			// var in = WhiteNoise.ar*0.01;
			var delay_scale=0.5, decay_scale=1, spread=1;
			var sig = table.collect{ arg item, i;
				// var pan = ~is_third.(item).asInteger; // separate third
				// var pan = i.mod(2); //ping pong
				var pan = i.mod(2) -0.5 /(table.size-i-1 /4 +1) +0.5; //center -> ping pong
				// var pan = i.mod(2) -0.5 /(i/8+1) +0.5; //ping pong -> center
				// var pan = spread * (i/(~table.size-1) -0.5) +0.5; //left -> right
				var atten = [pan, 1-pan];
				var transpose = 1;//(midinote - 43 - ~bell * (midinote>0)).midiratio;
				var freq = item[0] * transpose * ~transpose.midiratio;
				var amp = item[1] * 2.pow(0-atten);
				var decay = item[2] * (60).dbamp.log * decay_scale; // convert time constant to db60
				var phase = item[3];
				var haas_delay = atten*7e-4;
				var attack = 4e-3*(atten.max(0.5)-0.25);
				var delay = delay_scale*cumdelay[i] + haas_delay;
				// var delayed = DelayN.ar(actuation, delay, delay);
				var delayed = EnvGen.ar(Env.perc(0, 1e-3).delay(haas_delay + (delay_scale*cumdelay[i])), in) * WhiteNoise.ar;
				var partial = Formlet.ar(delayed, freq, attack, decay, amp);
				delay.postln;
				partial
			};

			sig = Mix(sig) ;/// 4;
			sig;

		}).play;
	};

	s.sync;

	// Synth(\bell_haas);
}
)


// master limiter
// austin bell indexing
// delayed upper partials -- extension/compression

Synth(\bell_detune, [decay_scale:5]);
Synth(\bell_detune_down, [decay_scale:5]);

Ndef.clear

Ndef(\train, {Impulse.ar(1)});
Ndef(\bell_actuated_70) <<> Ndef(\train);

NdefMixer.new(s)


m.p(\bell_haas_nobend).play
m.p(\_).collect({ arg e; ~buses[e[\midinote].asInteger].set(1); e}).play
// Pbindf(m.p(\bell_haas_nobend),
~buses


Synth(\bell_haas, [decay_scale:1]);


Synth(\bell_haas, [bend_to:9/8, decay_scale:1/2]);

Synth(\bell_haas, [delay_scale:1, decay_scale:1, spread:1]);
Synth(\bell_haas, [delay_scale:1/2, decay_scale:1, spread:1]);

Synth(\bell_haas, [delay_scale:1/4, decay_scale:1]);
Synth(\bell_haas, [delay_scale:1/4/4, decay_scale:0.7, spread:0.9]);
Synth(\bell_haas, [delay_scale:1/4/4/4, decay_scale:0.5, spread:0.7]);
Synth(\bell_haas, [delay_scale:1/4/4/4/4, decay_scale:0.35, spread:0.5]);
Synth(\bell_haas, [delay_scale:1/4/4/4/4/4, decay_scale:0.25, spread:0.3]);
Synth(\bell_haas, [delay_scale:1/4/4/4/4/4/4, decay_scale:0.2, spread:0.2]);
Synth(\bell_haas, [delay_scale:0, decay_scale:0.7, spread:0.1]);

Synth(\bell_haas, [delay_scale:1/4, decay_scale:1]);




//// scratch


)