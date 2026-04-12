// fluidsynth through blackhole is glitchy
// don't understand why
// much worse when using aggregate device
// but still a problem with just blackhole
// maybe try agg. device as both input and output? -- no

// could do analog loopback and use only kmix...

(
s.options.sampleRate = 48000;
s.options.numInputBusChannels = 8;
s.options.numOutputBusChannels = 10;
s.options.hardwareBufferSize = 64;
s.options.blockSize = 64;
s.options.inDevice =  "K-Mix";
// s.options.inDevice =  "BlackHole 16ch";
// s.options.inDevice =  "kmix+blackhole";
// s.options.outDevice =  "kmix+blackhole";
s.options.outDevice = "K-Mix";
s.options.numWireBufs = 512;
s.options.memSize = 8192*256;

s.waitForBoot{
	var irbufs, bufsize;
	var vfs = [-0.25,-0.125pi,-1/1pi,0.11111]*10;

	~fftsize = 256;

	// stereo impulse response in two buffers
	irbufs = 2.collect{ |i| Buffer.readChannel(s, "/Users/victor/Dropbox/recordings/djupavik/djup-impulse-hpf-bpf.wav", channels:[i])};
	s.sync;

	bufsize = PartConv.calcBufSize(~fftsize, irbufs[0]);

	~irspectra = 2.collect{Buffer.alloc(s, bufsize, 1)};
	2.do{ |i| ~irspectra[i].preparePartConv(irbufs[i], ~fftsize)};
	s.sync;

	~verb = { arg sig; FreqShift.ar(PartConv.ar(sig, ~fftsize, ~irspectra.collect(_.bufnum)), vfs[0..(sig.size-1)])};
	irbufs.do(_.free); // don't need time domain data anymore, just needed spectral version

	MIDIClient.init;
	MIDIIn.connectAll;
	~midi = MIDIOut.newByName("IAC Driver", "Bus 1").latency_(0);
	// ~midi = MIDIOut.newByName("To iipyper 1", "To iipyper 1").latency_(0);
	// ~midi = MIDIOut.newByName("fluidsynth", "fluidsynth").latency_(0);

	~channels = 4;
	~rec_bus = Bus.audio(s, ~channels*4+1);


}
)

// should get back original impulse response
/*(
~synth.free;
~synth = {
	var input = Impulse.ar(1);
	Limiter.ar(~verb.(input));
}.play
)*/
(
Ndef(\roomsim, {
	var in = SoundIn.ar(0);
	// var in = SoundIn.ar([6,7]);
	Limiter.ar(~verb.(in)*0.1, 0.95, dur:5e-3);
	// Limiter.ar(~verb.(FreqShift.ar(in, [-0.25,-0.125pi,-1/1pi,0.11111]*10))*0.1, 0.95, dur:5e-3);
}).play(8,numChannels:2);

// ~rates = [1/2,1/4,1/8,1/16,1/32,1/64];
// ~rates = [1/2,1/3,1/4,1/5,1/6,1/7,1/8];
// ~rates = 0.995*[1,1/2,1/4,1/8,1/16,1/32,1/64] + 0.0003;
~rates = 0.995*[1/2,1/4,1/8,1/16,1/32,1/64] + 0.0003;
// ~rates = (pi).pow(0-[1,2,3]) ++ [1/2,1/4,1/8,1/16];
~pitchdown = {
	arg in;
	var bdur = BlockSize.ir*SampleDur.ir;
	var ramp = 5e-3;//bdur;
	var maxt = 30;
	//detect onsets
	var chain = FFT(LocalBuf(256), in);
	var ons = Trig.ar(K2A.ar(Onsets.kr(chain, \thresh.kr(0.9), \complex)), ramp);
	// var ons = Onsets.kr(chain, 0.5, \complex);
	// delay line jumps to present on onset
	var tgl = ToggleFF.ar(ons);
	var route = [tgl, 1-tgl];
	var dt = Sweep.ar(route);
	var env = Slew.ar(route, 1/ramp, 1/ramp);//.lag(0.001);
	// var decay = Slew.ar(K2A.ar(1-route), SampleRate.ir, 1/maxt);
	// var del = Mix(~rates.collect{ |r| DelayC.ar(in, maxt, dt*(1-r) + bdur)}.flop)*env*decay;
	var del = ~rates.collect{ |r| var d = dt*(1-r); var decay = (1-(d/maxt)).clip(0,1); Mix(DelayC.ar(in, maxt, d)*decay*env)};
	// dt.poll;
	del
};
~getpitch = {
	arg x;
	// ZeroCrossing.ar(x).poll;
	// DC.ar(777);
	// ZeroCrossing.ar(x);
	ZeroCrossing.ar(Integrator.ar(x, 0.99)).lag(5e-3);
	// (Integrator.ar(ZeroCrossing.ar(x), 0.75)%5000).lag(1e-3); //crazy style
	// Integrator.ar(ZeroCrossing.ar(x).log.sanitize, 0.75).exp;
};

Ndef(\tracking_notch, {
	// var in = SoundIn.ar([0,1]);////DEBUG
	var in = SoundIn.ar([6,7]);
	var k0 = \k0.kr(1, 500e-3);
	var env, out, am, f0, f1, shift, shift0, relamp, rot, amp;
	//detect pitch
	var pitch = ~getpitch.(in);
	var proc = in;
	proc = Notch.ar(proc, pitch, rq:1);
	proc = CombC.ar(proc, delaytime:Sanitize.ar(1/pitch).lag(5e-3), decaytime:-inf);
	proc = proc*k0 + (1-k0 * in);
	env = Amplitude.ar(in) / (Amplitude.ar(proc)+1e-2);
	out = proc*env.pow(k0);
	f0 = pitch;
	f1 = f0/16;
	// f1 = 110;
	shift0 = FreqShift.ar(out, 0-f0);
	shift = FreqShift.ar(out, f1-f0 * k0.pow(2));

	am = PanAz.ar(~channels, shift[0], shift0[1]*2*k0.pow(2)) + PanAz.ar(~channels, shift[1], shift0[0]*2*k0.pow(2) + 1);
	// am = am/2 + Integrator.ar(am, 0.999)/2;

	out = out.collect(~pitchdown).flatten;
	amp = Amplitude.ar(HPZ1.ar(out));
	// out = [out[0]].collect(~pitchdown).flatten;
	relamp = amp.lag(3e-2) / (amp.lag(10) + (-30).dbamp);
	rot = Phasor.ar(1,[1,-1]*relamp/5e4,-1,1);

	// ([1,-1]*relamp/1e4).poll;
	// rot.poll;

	out = am ++ Mix(PanAz.ar(~channels, out, rot).scramble);

	out/2
});
)
(
MIDIdef.cc(\controller, {
	arg val, num, chan, src;
	var set = { |n,k,v| Ndef(n).set(k.postln, v.postln) };
	// [\cc, val, num, chan].postln;
	switch(num)
	//pots
	{32}{set.(\tracking_notch, \k0, val/127)}
	{33}{set.(\tracking_notch, \thresh, val/127*2)}
	{34}{set.(\analyzer, \thresh, val/127)}
	{35}{set.(\mixer, \k3, val/127)}
	//faders
	{36}{set.(\mixer, \fader_0, val/127)}
	{37}{set.(\mixer, \fader_1, val/127)}
	{38}{set.(\mixer, \fader_2, val/127)}
	{39}{set.(\mixer, \fader_3, val/127)}
},chan:0,srcID:MIDIClient.sources.detect { |e| e.device.containsi("Grid") }.uid
);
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

~get_pitchbend = {
	arg f;
	var semis = (f/440).log2*12;
	semis - semis.round * 16384;
};
Ndef(\analyzer, {
	// var x = SoundIn.ar(0);
	// var x = Mix(SoundIn.ar([6,7]));
	var in = \in.ar(0!4)[0..3];
	var min_dur = 0.09;
	var off_thresh = 0.1;

	in.do{ |x,i|
		var pitch = Tartini.kr(x);
		// delay onsets for better pitch tracking
		var chain = FFT(LocalBuf(512), DelayN.ar(x,0.2,0.03));
		var onsets = Trig.kr(Onsets.kr(chain, threshold:\thresh.kr(0.5), odftype:\rcomplex), min_dur);
		var amp = Amplitude.kr(x,0.03,0.03);
		var onset_amp = Latch.kr(amp, onsets);
		// for making noteoff: go high when onset, low when amp goes below % of onset value
		var duty = Schmidt.kr(amp / onset_amp, off_thresh, 0.99);
		var bend = Sanitize.kr(~get_pitchbend.(pitch));

		duty = Trig1.kr(duty, min_dur); // min length

		// duty.poll;

		SendReply.kr(onsets, '/onset_pitch', [i]++pitch++[onset_amp]);
		SendReply.kr(1-duty, '/onset_pitch', [i]++DC.kr(0));
		SendReply.ar(Impulse.ar(30)*duty, '/bend', bend);
	}

});
// Ndef(\analyzer, {
// 	// var x = SoundIn.ar(0);
// 	// var x = Mix(SoundIn.ar([6,7]));
// 	var in = \in.ar(0!4)[0..3];
//
// 	in.do{ |x,i|
// 		var pitch = Tartini.kr(x);
// 		var chain = FFT(LocalBuf(512), x);
// 		var onsets = Trig.kr(Onsets.kr(chain, threshold:\thresh.kr(0.5), odftype:\rcomplex), BlockSize.ir*SampleDur.ir) ;
// 		var del_onsets = Delay1.kr(onsets);
// 		var amp = Amplitude.kr(x);
// 		var onset_amp = Latch.kr(amp, del_onsets);
// 		// subtracting undelayed onsets to ensure offset occurs
// 		var duty = Schmidt.kr(amp / onset_amp - onsets, 0.1, 0.99);
// 		var bend = Sanitize.kr(~get_pitchbend.(pitch));
//
// 		duty = duty + Trig1.kr(duty, 0.09); // min length + rate limit
//
// 		duty.poll;
//
// 		SendReply.kr(duty, '/onset_pitch', [i]++pitch++[onset_amp]);
// 		SendReply.kr(1-duty, '/onset_pitch', [i]++DC.kr(0));
// 		SendReply.ar(Impulse.ar(30)*duty, '/bend', bend);
// 	}
//
// });

~pitch = Dictionary();
OSCdef(\tomidi, {
	arg msg;

	var chan = msg[3].asInteger;
	var f0 = msg[4];
	var confidence = msg[5];
	var amp = msg[6];
	// var pitchbend = ~get_pitchbend.(f0);
	// msg.postln;

	(f0 > 0).if{
		var pitch = f0.cpsmidi.round.asInteger.clip(0,127);
		var vel = (amp.clip(0,1).pow(0.25)*127).asInteger.clip(1,127);
		// (~pitch[chan]!=pitch).if{ // don't retrigger same pitch
			~pitch[chan].notNil.if{
				// retrigger -- send noteOff
				[chan, ~pitch[chan], \off].postln;
				~midi.noteOff(chan, ~pitch[chan], 0);
			};
			~pitch[chan] = pitch;
			// send noteOn
			[chan, pitch, vel].postln;
			~midi.noteOn(chan, pitch, vel);
	// }
	}{
		var pitch = ~pitch[chan];
		pitch.notNil.if{
			// send noteOff
			[chan, ~pitch[chan], \off].postln;
			~midi.noteOff(chan, ~pitch[chan], 64);
		};
		~pitch[chan] = nil;
	}

}, '/onset_pitch');
// ~pitch = Dictionary();
// OSCdef(\tomidi, {
// 	arg msg;
//
// 	var chan = msg[3].asInteger;
// 	var f0 = msg[4];
// 	var confidence = msg[5];
// 	var amp = msg[6];
// 	// var pitchbend = ~get_pitchbend.(f0);
// 	// msg.postln;
//
// 	(f0 > 0).if{
// 		var pitch = f0.cpsmidi.round.asInteger;
// 		var vel = (amp.clip(0,1).pow(0.25)*127).asInteger.clip(1,127);
// 		~pitch[chan] = pitch;
// 		// send noteOn
// 		[chan, pitch, vel].postln;
// 		~midi.noteOn(chan, pitch, vel);
// 	}{
// 		var pitch = ~pitch[chan];
// 		pitch.notNil.if{
// 			// send noteOff
// 			[chan, ~pitch[chan], \off].postln;
// 			~midi.noteOff(chan, ~pitch[chan], 64);
// 		}
// 	}
//
// }, '/onset_pitch');

~bend = 0;
~lag = 0.99;
~midi_chans = 6;
~bend_rate = 20;
~send_time =
OSCdef(\bend, {
	arg msg;

	var bend = msg[3].asInteger;
	~bend = ~bend*~lag + (1-~lag*bend);

	// [\bend, bend].postln;
	// ~midi_chans.do{ |i| ~midi.bend(i, ~bend)};

}, '/bend');

// ~midi_chans.do{ |i| ~midi.allNotesOff(i)};

Tdef(\sendbend, {loop{
	(1/~bend_rate).wait;
	~midi_chans.do{ |i| ~midi.bend(i, ~bend)};
}}).play;


// IIR crossover, Limiter on sub and PV_Compander on rest
// Limiter delay is dur*2
// IFFT needs to be scaled by 2*hop
// FFT delay is fft_size - block_size
~spectral_comp = {
	arg out;
	var	limit_level=\limit_level.kr(-24).dbamp; // base limit
	var slope=\slope.kr(0.2);
	var expand=\expand.kr(1);
	// var dry_level=\dry_level.kr(-45).dbamp;
	var fft_size=1024;
	var hop=0.25;
	var lo=\lo.kr(100); // sub crossover
	var lo_adjust=\lo_adjust.kr(6).dbamp; //raise limit for sub
	var fs = [700,2700,5500,2000]; //band centers
	var gs = [6,-12,3,-6]; // raise limit for bands
	var qs = [2,1,0.5,2]; // rq for bands
	var filt = { |i| (i+1==fs.size).if{BHiShelf}{BPeakEQ}};
	var fft,lp,hp;
	// preemphasis
	fs.size.do{ |i| out = filt.(i).ar(out, fs[i], qs[i], 0-gs[i])};
	// IIR crossover
	lp = LPF.ar(LPF.ar(out,lo),lo);
	hp = HPF.ar(HPF.ar(out,lo),lo);
	// spectral compander
	fft = FFT(LocalBuf(fft_size!out.size), hp, hop);
	fft = PV_Compander(
		fft, fft_size.sqrt*limit_level, expand, slope);
	hp = IFFT(fft)*2*hop;
	// sub limiter
	lp = Limiter.ar(lp, limit_level*lo_adjust,
		fft_size-BlockSize.ir*SampleDur.ir/2);

	out = lp + hp;
	fs.size.do{ |i| out = filt.(i).ar(out, fs[i], qs[i], gs[i])};

	out = LeakDC.ar(out);

	out
};

Ndef(\mixer, {
	var mic = SoundIn.ar([0]);
	var in = \in.ar(0!8);
	var noise = in[0..3];
	var tail = in[4..7];
	var fluid = SoundIn.ar([2,3,4,5]);
	// var dry = SoundIn.ar([6,7]);
	var fd0 = \fader_0.kr(0, 3e-2);
	var fd1 = \fader_1.kr(0, 3e-2);
	var fd2 = \fader_2.kr(0, 3e-2);
	var fd3 = \fader_3.kr(0, 3e-2);
	var fade = { |sig, fd, fr| fd*
		BHiShelf.ar(
			BLowPass.ar(sig, LinExp.kr(fd, 0, 1, fr, SampleRate.ir/2-1)),
			fr/2, 1, fd.ampdb.clip(-100,0))
		};
	var fade2 = { |sig, fd, fr| fd*
		BHiShelf.ar(
			MidEQ.ar(sig,fr,4/(1+fd),-30*(1-fd)),
			fr/2,1,-50*(1-fd))
	};

	var out, fft, fft2, comp_dry, verb;

	var flamp = Amplitude.ar(fluid).lag(3e-2);
	var relamp = flamp / (Amplitude.ar(fluid).lag(10) + (-40).dbamp);
	// var rot = Phasor.ar(0,[1,-1]*relamp/1e4,-1,1);
	var rot = Phasor.ar(0,[1,-1]*2.pow(-2*relamp-2)*1e-4,-1,1);

	var flgain = fd2+1;

	fluid = (
		fluid
		+ BMoog.ar(fluid, ZeroCrossing.ar(fluid).clip(1000,5000).lag(0.5+fd2), mode:2, q:0.8, mul:fd2.pow(0.5))
		// + BMoog.ar(fluid,(flamp.pow(0.5)*30000).clip(50,3000).lag(0.2), mode:0, q:0.2)
		);
	fluid = (fluid*flgain/(flamp + (-30).dbamp)).sin * (flamp + (-30).dbamp)/flgain.sqrt;

	fluid = Mix(PanAz.ar(~channels, fluid, rot));

	// tail.poll;

	// noise = fade.(noise,fd0,1000);
	noise = fade2.(noise,fd0,3000);
	tail = fade.(tail/2,fd1,200);
	fluid = fade.(fluid*8,fd2,5000);

	out = noise + tail + fluid;
	out = ~spectral_comp.(out);

	verb = ~verb.(fade.(out/8,fd3,3000));

	out = verb + out;

	/// STEREO
	// out = out[0..1]*0.2 + out[2..3].reverse;
	out = BHiShelf.ar(out[0..1], 5000, db:-5) + BLowShelf.ar(out[2..3], 5000, db:-5).reverse;


	// tuning to space
	out = BLowShelf.ar(out, 200, db:\k3.kr(0,300e-3)*(-12));
	// out = MidEQ.ar(out, 500, 2, -6);

	// out = Splay.ar(fluid);

	Out.ar(~rec_bus.index, -20.dbamp*(noise++tail++fluid++verb++mic));

	Limiter.ar(out, dur:5e-3);


}).play(4,numChannels:~channels);

Ndef(\mixer).set(\in, Ndef(\tracking_notch));
Ndef(\analyzer).set(\in, Ndef(\tracking_notch));


)

Ndef(\test, {4.collect(WhiteNoise.ar*0.1)}).play(4,numChannels:~channels);
// Ndef(\test, {4.collect(PinkNoise.ar*0.1)}).play(4,numChannels:~channels);
// Ndef(\test, {PinkNoise.ar!4*0.1}).play(4,numChannels:~channels);
Ndef(\test).free;

// check headphone out - should be discrete, gain up
// 1 to 20db
// 3/4 and 5/6 to -10db
// all outputs to 0db

// terminal apps!!

// fluidsynth -v -o synth.sample-rate=48000 -o synth.audio-channels=2 -o synth.audio-groups=2 -o audio.coreaudio.device='K-Mix' -o midi.portname='fluidsynth' -o synth.midi-bank-select=mma '/Users/victor/soundfonts/Timbres of Heaven (XGM) 4.00(G).sf2'

// notochord homunculus --midi-in "IAC Driver Bus 1" --midi-out "fluidsynth,IAC Driver Bus 2" --thru --send-pc --max-time 1 --initial-stop --seed 0 --stop-on-end --preset-file ~/code-music/python/2025-10-05-homunculus.toml --soundfont '/Users/victor/soundfonts/Timbres of Heaven (XGM) 4.00(G).sf2'


// RECORD!!
r = Recorder(s).record(bus:~rec_bus.index, numChannels:~rec_bus.numChannels);

// TIMER!!
//